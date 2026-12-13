/**
 * @file tabviewmodel.cpp
 * @brief Converts QML dictionaries into typed tab view item storage.
 */

#include <new>
#include <utility>
#include "cxx/cxx_def.h"
#include "Qtx/qtx_def.h"
#include "QuickKit/tabviewmodel.h"

std::unique_ptr<cxx::item> QuickKit::TabViewItem::clone(const cxx::item *src) const
{
    CHECK_PTR_RETURN_VALUE(src, {})

    /** @brief Reject sources whose dynamic type cannot supply tab view item state. */
    const auto itemT{dynamic_cast<const TabViewItem *>(src)};

    if (!itemT)
    {
        LOG_ERROR("TabViewItem::clone: source has an unexpected dynamic type.");

        return {};
    }

    return std::unique_ptr<cxx::item>{new(std::nothrow) TabViewItem{*itemT}};
}

QuickKit::TabViewModel::TabViewModel(QObject *parent)
    :Qtx::AbstractListModel{parent}
{
}

bool QuickKit::TabViewModel::append(const QVariantMap &dict)
{
    auto item{makeItem(dict)};

    if (!item)
    {
        LOG_ERROR("TabViewModel::append: failed to build a tab view item.");

        return false;
    }

    return Qtx::AbstractListModel::append(std::move(item));
}

bool QuickKit::TabViewModel::insert(int index, const QVariantMap &dict)
{
    auto item{makeItem(dict)};

    if (!item)
    {
        LOG_ERROR("TabViewModel::insert: failed to build a tab view item.");

        return false;
    }

    return Qtx::AbstractListModel::insert(index, std::move(item));
}

bool QuickKit::TabViewModel::set(int index, const QVariantMap &dict)
{
    const auto source{itemAt(index)};

    if (!source)
    {
        LOG_ERROR("TabViewModel::set: no item at row {}.", index);

        return false;
    }

    /** @brief Clone the stored dynamic type so the existing immutable ID is preserved. */
    auto replacementOwner{source->clone(source)};

    if (!replacementOwner)
    {
        LOG_ERROR("TabViewModel::set: failed to clone the item at row {}.", index);

        return false;
    }

    const auto replacement{dynamic_cast<TabViewItem *>(replacementOwner.get())};

    if (!replacement)
    {
        LOG_ERROR("TabViewModel::set: item at row {} is not a TabViewItem.", index);

        return false;
    }

    if (!applyDict(replacement, dict))
    {
        LOG_ERROR("TabViewModel::set: failed to apply the dictionary at row {}.", index);

        return false;
    }

    return Qtx::AbstractListModel::set(replacement);
}

bool QuickKit::TabViewModel::setText(int index, const QString &text)
{
    return Qtx::AbstractListModel::setData(this->index(index, 0), text,
                                           static_cast<int>(Qtx::ModelRole::Name));
}

bool QuickKit::TabViewModel::setClosable(int index, bool closable)
{
    const auto updated{Qtx::AbstractListModel::setData(this->index(index, 0), closable,
                                                       static_cast<int>(ModelRole::IsClosable))};

    if (!updated)
    {
        LOG_WARN("TabViewModel::setClosable: failed to update row {}.", index);
    }

    return updated;
}

QVariant QuickKit::TabViewModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.model() != this || 0 != index.column()) return {};

    const auto baseValue{Qtx::AbstractListModel::data(index, role)};

    if (baseValue.isValid()) return baseValue;

    const auto item{dynamic_cast<const TabViewItem *>(itemAt(index.row()))};

    if (!item)
    {
        LOG_WARN("TabViewModel::data: invalid tab view item at row {}.", index.row());

        return {};
    }

    if (static_cast<int>(ModelRole::IsSeparator) == role)
    {
        return item->isSeparator;
    }
    else if (static_cast<int>(ModelRole::Icon) == role)
    {
        return item->icon;
    }
    else if (static_cast<int>(ModelRole::Page) == role)
    {
        return QVariant::fromValue(item->page);
    }
    else if (static_cast<int>(ModelRole::IsClosable) == role)
    {
        return item->isClosable;
    }

    return {};
}

bool QuickKit::TabViewModel::setData(const QModelIndex &index, const QVariant &value, int role)
{
    if (!index.isValid() || index.model() != this || 0 != index.column())
    {
        LOG_WARN("TabViewModel::setData: invalid index.");

        return false;
    }

    if (static_cast<int>(ModelRole::IsSeparator) != role
        && static_cast<int>(ModelRole::Icon) != role
        && static_cast<int>(ModelRole::Page) != role
        && static_cast<int>(ModelRole::IsClosable) != role)
    {
        return Qtx::AbstractListModel::setData(index, value, role);
    }

    const auto item{dynamic_cast<TabViewItem *>(itemAt(index.row()))};

    if (!item)
    {
        LOG_ERROR("TabViewModel::setData: invalid tab view item at row {}.", index.row());

        return false;
    }

    if (static_cast<int>(ModelRole::IsSeparator) == role)
    {
        item->isSeparator = value.toBool();
    }
    else if (static_cast<int>(ModelRole::Icon) == role)
    {
        item->icon = value.toString();
    }
    else if (static_cast<int>(ModelRole::IsClosable) == role)
    {
        item->isClosable = value.toBool();
    }
    else
    {
        item->page = qvariant_cast<QQmlComponent *>(value);
    }

    emit dataChanged(index, index, {role});

    return true;
}

QHash<int, QByteArray> QuickKit::TabViewModel::roleNames() const
{
    auto roles{Qtx::AbstractListModel::roleNames()};

    roles[static_cast<int>(Qtx::ModelRole::Name)] = "text";
    roles[static_cast<int>(ModelRole::IsSeparator)] = "isSeparator";
    roles[static_cast<int>(ModelRole::Icon)] = "icon";
    roles[static_cast<int>(ModelRole::Page)] = "page";
    roles[static_cast<int>(ModelRole::IsClosable)] = "isClosable";

    return roles;
}

std::unique_ptr<QuickKit::TabViewItem> QuickKit::TabViewModel::makeItem(const QVariantMap &dict)
{
    auto item{std::unique_ptr<TabViewItem>{new(std::nothrow) TabViewItem{}}};

    CHECK_PTR_RETURN_VALUE(item, {})

    if (!applyDict(item.get(), dict)) return {};

    return item;
}

bool QuickKit::TabViewModel::applyDict(TabViewItem *item, const QVariantMap &dict)
{
    CHECK_PTR_RETURN_FALSE(item)

    const auto text{dict.value(QStringLiteral("text")).toString().toUtf8()};

    item->name.assign(text.constData(), static_cast<std::size_t>(text.size()));
    item->isSeparator = dict.value(QStringLiteral("isSeparator")).toBool();
    item->icon = dict.value(QStringLiteral("icon")).toString();
    item->page = qvariant_cast<QQmlComponent *>(dict.value(QStringLiteral("page")));
    item->isClosable = dict.value(QStringLiteral("isClosable")).toBool();

    return true;
}
