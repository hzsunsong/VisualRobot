/**
 * @file abstractlistmodel_p.h
 * @brief Row storage, ID index, and modification state for the list model.
 */

#ifndef ABSTRACTLISTMODEL_P_H
#define ABSTRACTLISTMODEL_P_H
#include <map>
#include <vector>
#include "cxx/list_item.h"
#include "abstractlistmodel.h"
#include "object_p.h"

namespace Qtx
{
    /**
     * @brief Provides extensible private storage for AbstractListModel.
     * @details Reuses the non-owning back-reference inherited from ObjectPrivate;
     *          ownership is managed by the model through Object.
     */
    class AbstractListModelPrivate : public ObjectPrivate
	{
		Q_DECLARE_PUBLIC(AbstractListModel)
	public:
        DELETE_CLASS_DEFAULT_OPERATION_V(AbstractListModelPrivate);

        /**
         * @brief Validates and inserts an owned item between matching insertion notifications.
         * @param[in] row Zero-based insertion row in [0, items.size()].
         * @param[in,out] item Item to insert; successful insertion leaves this pointer empty.
         * @return True on insertion; false for invalid input, a duplicate ID, or the row limit.
         * @pre Called through the owner on the UI thread with its modification guard active.
         */
        bool insert(int row, std::unique_ptr<cxx::list_item> &&item);

        /**
         * @brief Removes a contiguous row range and its ID index entries.
         * @param[in] row First row to remove.
         * @param[in] count Number of rows to remove.
         * @return True on removal; false for an invalid range.
         * @pre Called through the owner on the UI thread with its modification guard active.
         */
        bool remove(int row, int count);

        /**
         * @brief Moves a contiguous row range and reports the repositioning.
         * @param[in] from First source row.
         * @param[in] to Destination row of the range.
         * @param[in] count Number of rows to move.
         * @return True when the range is already in place or the move succeeds.
         * @pre Called through the owner on the UI thread with its modification guard active.
         */
        bool move(int from, int to, int count);

        /**
         * @brief Replaces the item whose ID matches the source between change notifications.
         * @param[in] item Source item whose ID selects the target.
         * @return True when the ID matches and cloning succeeds; false otherwise.
         * @pre Called through the owner on the UI thread with its modification guard active.
         */
        bool set(const cxx::list_item *item);

        /**
         * @brief Releases items and lookup storage between matching reset notifications.
         * @pre Called through the owner on the UI thread with its modification guard active.
         */
        void clear();

        /** @brief Blocks synchronous reentrant changes throughout modification notifications. */
        bool modifying{false};
        /** @brief Owns items in row order; all growth must respect the Qt int row limit. */
        std::vector<std::unique_ptr<cxx::list_item>> items;
        /** @brief Non-owning ID lookup kept consistent with items owned by items. */
        std::map<uint64_t, cxx::list_item *> itemsT;
	};
}

#endif // ABSTRACTLISTMODEL_P_H
