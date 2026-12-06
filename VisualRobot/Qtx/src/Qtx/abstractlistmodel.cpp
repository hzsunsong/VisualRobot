/**
 * @file abstractlistmodel.cpp
 * @brief List role queries and protection against reentrant modifications.
 */

#include <QScopedValueRollback>
#include "cxx/cxx_def.h"
#include "abstractlistmodel.h"
#include "abstractlistmodel_p.h"
#include "qtx_def.h"

Qtx::AbstractListModel::AbstractListModel(QObject *parent)
:AbstractListModel{new(std::nothrow) AbstractListModelPrivate, parent}
{
    Q_D(AbstractListModel);

    if (!d) spdlog::error("AbstractListModel: private implementation allocation failed.");
}

Qtx::AbstractListModel::~AbstractListModel() = default;

int Qtx::AbstractListModel::rowCount(const QModelIndex &parent) const
{
    Q_D(const AbstractListModel);

    CHECK_PTR_RETURN_VALUE(d, 0)

    return parent.isValid() ? 0 : static_cast<int>(d->items.size());
}

QVariant Qtx::AbstractListModel::data(const QModelIndex &index, int role) const
{
    Q_D(const AbstractListModel);

    CHECK_PTR_RETURN_VALUE(d, {})

    if (!index.isValid() || index.model() != this
        || 0 != index.column() || d->items.empty())
    {
        return {};
    }

    const auto row{index.row()};

    if (row < 0 || row >= static_cast<int>(d->items.size()))
    {
        spdlog::debug("AbstractListModel::data: row {} is outside [0, {}).",
                      row, d->items.size());

        return {};
    }

    const auto item{d->items[static_cast<std::size_t>(row)].get()};

    if (!item)
    {
        spdlog::error("AbstractListModel::data: null item at row {}.", row);

        return {};
    }

    if (static_cast<int>(ModelRole::Id) == role)
    {
        return item->id;
    }
    else if (static_cast<int>(ModelRole::Name) == role)
    {
        return QString::fromLocal8Bit(item->name.data(),
                                      static_cast<int>(item->name.size()));
    }

    return {};
}

bool Qtx::AbstractListModel::setData(const QModelIndex &index, const QVariant &value, int role)
{
    Q_D(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(d)

    if (!index.isValid() || index.model() != this || 0 != index.column())
    {
        spdlog::warn("AbstractListModel::setData: invalid index.");

        return false;
    }

    const auto row{index.row()};

    if (row < 0 || row >= static_cast<int>(d->items.size()))
    {
        spdlog::warn("AbstractListModel::setData: row {} is outside [0, {}).",
                     row, d->items.size());

        return false;
    }

    const auto item{d->items[static_cast<std::size_t>(row)].get()};

    CHECK_PTR_RETURN_FALSE(item)

    if (static_cast<int>(ModelRole::Id) == role)
    {
        spdlog::warn("AbstractListModel::setData: the id role is immutable.");

        return false;
    }

    if (static_cast<int>(ModelRole::Name) != role)
    {
        spdlog::warn("AbstractListModel::setData: unsupported role {}.", role);

        return false;
    }

    const auto name{value.toString().toLocal8Bit()};

    item->name.assign(name.constData(), static_cast<std::size_t>(name.size()));
    emit dataChanged(index, index, {role});

    return true;
}

QHash<int, QByteArray> Qtx::AbstractListModel::roleNames() const
{
    return {{static_cast<int>(ModelRole::Id), ID_ROLE_NAME},
            {static_cast<int>(ModelRole::Name), NAME_ROLE_NAME}};
}

int Qtx::AbstractListModel::count() const
{
    return rowCount();
}

QVariant Qtx::AbstractListModel::get(int row) const
{
    Q_D(const AbstractListModel);

    CHECK_PTR_RETURN_VALUE(d, {})

    if (row < 0 || row >= static_cast<int>(d->items.size()))
    {
        spdlog::warn("AbstractListModel::get: row {} is outside [0, {}).",
                     row, d->items.size());

        return {};
    }

    const auto idx{index(row)};

    if (!idx.isValid())
    {
        spdlog::warn("AbstractListModel::get: invalid model index for row {}.", row);

        return {};
    }

    QVariantMap dict;
    const auto roles{roleNames()};

    for (auto itor{roles.cbegin()}; itor != roles.cend(); ++itor)
    {
        dict.insert(QString::fromUtf8(itor.value()), data(idx, itor.key()));
    }

    return QVariant::fromValue(dict);
}

cxx::list_item *Qtx::AbstractListModel::itemAt(int row)
{
    Q_D(AbstractListModel);

    CHECK_PTR_RETURN_VALUE(d, nullptr)

    if (row < 0 || row >= static_cast<int>(d->items.size()))
    {
        spdlog::warn("AbstractListModel::itemAt: row {} is outside [0, {}).",
                     row, d->items.size());

        return nullptr;
    }

    const auto item{d->items[static_cast<std::size_t>(row)].get()};

    if (!item) spdlog::error("AbstractListModel::itemAt: null item at row {}.", row);

    return item;
}

const cxx::list_item *Qtx::AbstractListModel::itemAt(int row) const
{
    Q_D(const AbstractListModel);

    CHECK_PTR_RETURN_VALUE(d, nullptr)

    if (row < 0 || row >= static_cast<int>(d->items.size()))
    {
        spdlog::warn("AbstractListModel::itemAt: row {} is outside [0, {}).",
                     row, d->items.size());

        return nullptr;
    }

    const auto item{d->items[static_cast<std::size_t>(row)].get()};

    if (!item) spdlog::error("AbstractListModel::itemAt: null item at row {}.", row);

    return item;
}

bool Qtx::AbstractListModel::append(std::unique_ptr<cxx::list_item> &&item)
{
    return insert(rowCount(), std::move(item));
}

bool Qtx::AbstractListModel::insert(int row, std::unique_ptr<cxx::list_item> &&item)
{
    Q_D(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(d)

    /** @brief Reject synchronous reentrant changes until the active notification sequence ends. */
    if (d->modifying)
    {
        spdlog::warn("AbstractListModel::insert: rejected during an active modification.");

        return false;
    }

    QScopedValueRollback<bool> guard{d->modifying, true};

    return d->insert(row, std::move(item));
}

bool Qtx::AbstractListModel::set(const cxx::list_item *item)
{
    Q_D(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(d)

    /** @brief Reject synchronous reentrant changes until the active notification sequence ends. */
    if (d->modifying)
    {
        spdlog::warn("AbstractListModel::set: rejected during an active modification.");

        return false;
    }

    QScopedValueRollback<bool> guard{d->modifying, true};

    return d->set(item);
}

bool Qtx::AbstractListModel::move(int from, int to, int count)
{
    Q_D(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(d)

    /** @brief Reject synchronous reentrant changes until the active notification sequence ends. */
    if (d->modifying)
    {
        spdlog::warn("AbstractListModel::move: rejected during an active modification.");

        return false;
    }

    QScopedValueRollback<bool> guard{d->modifying, true};

    return d->move(from, to, count);
}

bool Qtx::AbstractListModel::remove(int row, int count)
{
    Q_D(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(d)

    /** @brief Reject synchronous reentrant changes until the active notification sequence ends. */
    if (d->modifying)
    {
        spdlog::warn("AbstractListModel::remove: rejected during an active modification.");

        return false;
    }

    QScopedValueRollback<bool> guard{d->modifying, true};

    return d->remove(row, count);
}

void Qtx::AbstractListModel::clear()
{
    Q_D(AbstractListModel);

    CHECK_PTR_RETURN(d)

    /** @brief Reject synchronous reentrant changes until the active notification sequence ends. */
    if (d->modifying)
    {
        spdlog::warn("AbstractListModel::clear: rejected during an active modification.");

        return;
    }

    QScopedValueRollback<bool> guard{d->modifying, true};
    d->clear();
}

Qtx::AbstractListModel::AbstractListModel(AbstractListModelPrivate *dd, QObject *parent)
    :QAbstractListModel(parent),
    Object{dd}
{
}
