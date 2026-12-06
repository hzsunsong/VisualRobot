/**
 * @file abstractlistmodel_p.cpp
 * @brief Item storage updates enclosed in Qt model notifications.
 */

#include <algorithm>
#include <iterator>
#include <limits>
#include <utility>
#include "cxx/cxx_def.h"
#include "cxx/cxx_kit.h"
#include "abstractlistmodel_p.h"

bool Qtx::AbstractListModelPrivate::insert(int row, std::unique_ptr<cxx::list_item> &&item)
{
    Q_Q(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(q)

    CHECK_PTR_RETURN_FALSE(item)

    const auto size{items.size()};

    if (row < 0 || static_cast<std::size_t>(row) > size)
    {
        spdlog::error("AbstractListModelPrivate::insert: row {} is outside [0, {}].",
                      row, size);

        return false;
    }

    const auto id{item->id};

    if (itemsT.cend() != itemsT.find(id))
    {
        spdlog::error("AbstractListModelPrivate::insert: duplicate id {}.", id);

        return false;
    }

    /** @brief Keep both row indexes and the resulting row count representable as int. */
    constexpr auto maxRows{std::numeric_limits<int>::max()};

    if (size >= static_cast<std::size_t>(maxRows))
    {
        spdlog::error("AbstractListModelPrivate::insert: row limit {} reached.", maxRows);

        return false;
    }

    q->beginInsertRows({}, row, row);
    const auto itemT{item.get()};
    items.insert(items.begin() + row, std::move(item));
    const auto insertedPair{itemsT.try_emplace(id, itemT)};
    q->endInsertRows();

    if (!insertedPair.second)
    {
        spdlog::error("AbstractListModelPrivate::insert: failed to index id {}.", id);

        return false;
    }

    emit q->countChanged();

    return true;
}

bool Qtx::AbstractListModelPrivate::remove(int row, int count)
{
    Q_Q(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(q)

    const auto size{items.size()};

    if (row < 0 || count <= 0 || static_cast<std::size_t>(row) >= size
        || static_cast<std::size_t>(count) > size - static_cast<std::size_t>(row))
    {
        spdlog::error("AbstractListModelPrivate::remove: invalid range row {}, count {}, size {}.",
                      row, count, size);

        return false;
    }

    const auto first{items.begin() + row};
    const auto last{first + count};
    q->beginRemoveRows({}, row, row + count - 1);

    for (auto itor{first}; itor != last; ++itor)
    {
        if (!*itor)
        {
            spdlog::error("AbstractListModelPrivate::remove: null item in range.");

            continue;
        }

        itemsT.erase((*itor)->id);
    }

    items.erase(first, last);
    q->endRemoveRows();

    emit q->countChanged();

    return true;
}

bool Qtx::AbstractListModelPrivate::move(int from, int to, int count)
{
    Q_Q(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(q)

    const auto size{static_cast<int>(items.size())};

    if (from < 0 || to < 0 || count <= 0 || from > size - count || to > size - count)
    {
        spdlog::error("AbstractListModelPrivate::move: invalid range from {}, to {}, count {}, size {}.",
                      from, to, count, size);

        return false;
    }

    if (from == to) return true;

    /** @brief Qt treats the destination child as the row before which items are reinserted. */
    const auto destination{to > from ? to + count : to};

    if (!q->beginMoveRows({}, from, from + count - 1, {}, destination))
    {
        spdlog::error("AbstractListModelPrivate::move: beginMoveRows rejected range {}..{} to {}.",
                      from, from + count - 1, destination);

        return false;
    }

    if (from < to)
    {
        std::rotate(items.begin() + from, items.begin() + from + count,
                    items.begin() + to + count);
    }
    else
    {
        std::rotate(items.begin() + to, items.begin() + from,
                    items.begin() + from + count);
    }

    q->endMoveRows();

    return true;
}

bool Qtx::AbstractListModelPrivate::set(const cxx::list_item *item)
{
    Q_Q(AbstractListModel);

    CHECK_PTR_RETURN_FALSE(q)

    CHECK_PTR_RETURN_FALSE(item)

    const auto id{item->id};
    const auto itorT{itemsT.find(id)};

    if (itemsT.cend() == itorT)
    {
        spdlog::error("AbstractListModelPrivate::set: id {} is not indexed.", id);

        return false;
    }

    const auto itor{std::find_if(items.begin(), items.end(), [&](const auto &itemT){
        if (!itemT) return false;

        return itemT->id == id;
    })};

    if (items.end() == itor)
    {
        spdlog::error("AbstractListModelPrivate::set: id {} has no owned item.", id);

        return false;
    }

    if (itor->get() != itorT->second)
    {
        spdlog::error("AbstractListModelPrivate::set: index mismatch for id {}.", id);

        return false;
    }

    /** @brief Clone with the stored item's dynamic type; the copy keeps the source ID. */
    auto replacement{(*itor)->clone(item)};

    if (!replacement)
    {
        spdlog::error("AbstractListModelPrivate::set: clone failed for id {}.", id);

        return false;
    }

    /** @brief Stored items are list_item or derived, so a successful clone is one too. */
    const auto replacementItem{dynamic_cast<cxx::list_item *>(replacement.get())};

    if (!replacementItem)
    {
        spdlog::error("AbstractListModelPrivate::set: clone for id {} is not a list_item.", id);

        return false;
    }

    /** @brief Re-point the ID index before the owning pointer destroys the replaced item. */
    itemsT[id] = replacementItem;
    (void)replacement.release();
    *itor = std::unique_ptr<cxx::list_item>{replacementItem};

    /** @brief The insertion limit guarantees a safe conversion for existing rows. */
    const auto row{static_cast<int>(std::distance(items.begin(), itor))};
    const auto idx{q->index(row)};
    emit q->dataChanged(idx, idx);

    return true;
}

void Qtx::AbstractListModelPrivate::clear()
{
    Q_Q(AbstractListModel);

    CHECK_PTR_RETURN(q)

    if (items.empty() && itemsT.empty()) return;

    q->beginResetModel();
    cxx::free(items);
    cxx::free(itemsT);
    q->endResetModel();

    emit q->countChanged();
}
