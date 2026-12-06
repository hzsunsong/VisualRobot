/**
 * @file abstractlistmodel.h
 * @brief Flat Qt list model with owned items and guarded notifications.
 */

#ifndef ABSTRACTLISTMODEL_H
#define ABSTRACTLISTMODEL_H
#include <cstdint>
#include <memory>
#include <QAbstractListModel>
#include <QVariant>
#include "object.h"
#include "qtx_export.h"

namespace cxx
{
    struct item;
    struct list_item;
}

namespace Qtx
{
	class AbstractListModelPrivate;

    /**
     * @brief Provides an abstract list model base with extensible private storage.
     * @details Object owns the application-specific private implementation independently
     *          of the private storage maintained by the Qt model base.
     * @note The QObject-derived base is kept first for Qt meta-object generation.
     * @pre Construct and access the model on the UI thread. Direct item changes require
     *      the corresponding model notifications to refresh attached views.
     */
    class QTX_EXPORT AbstractListModel : public QAbstractListModel, public Object
	{
		Q_OBJECT
		/** @brief Selects Object private storage to avoid ambiguity with QObject::d_ptr. */
		Q_DECLARE_PRIVATE_D(Object::d_ptr, AbstractListModel)
        Q_DISABLE_COPY_MOVE(AbstractListModel)
        /** @brief Number of owned items, matching the ListModel.count contract. */
        Q_PROPERTY(int count READ count NOTIFY countChanged)
	public:
        /**
         * @brief Constructs the model and attempts to allocate its private implementation.
         * @param[in] parent Parent passed to QAbstractListModel, or nullptr for no parent.
         * @note If private implementation allocation fails, queries return no rows or data.
         */
        explicit AbstractListModel(QObject *parent = nullptr);
        /**
         * @brief Destroys owned items and private storage through the Object base.
         */
        virtual ~AbstractListModel() override;

        /**
         * @brief Reports the number of items at the root of this flat model.
         * @param[in] parent Parent index; a valid parent has no child rows.
         * @return Root item count, or zero for a valid parent or unavailable storage.
         */
        int rowCount(const QModelIndex &parent = QModelIndex()) const override;
        /**
         * @brief Reads an item's ID or name for the requested custom role.
         * @param[in] index Index belonging to this model, in column zero.
         * @param[in] role Custom role declared by Qtx::ModelRole.
         * @return Role data, or an invalid QVariant for unsupported roles or invalid indexes.
         * @note Names are decoded using the local 8-bit encoding; DisplayRole is not handled.
         */
        QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
        /**
         * @brief Writes a role value to an existing item.
         * @param[in] index Index belonging to this model, in column zero.
         * @param[in] value New role value.
         * @param[in] role Custom role declared by Qtx::ModelRole.
         * @return True when the role is writable and the value is applied; false otherwise.
         * @note The immutable ID role always rejects writes. Name values are encoded
         *       using the local 8-bit encoding.
         */
        bool setData(const QModelIndex &index, const QVariant &value,
                     int role = Qt::EditRole) override;
        /** @brief Maps the custom ID and name roles to names used by Qt Quick delegates. */
        QHash<int, QByteArray> roleNames() const override;

        /**
         * @brief Returns the number of owned items.
         * @return Row count of the model root.
         */
        int count() const;

        /**
         * @brief Reads an item as a dictionary of all exposed roles.
         * @param[in] row Zero-based row to read.
         * @return QVariantMap containing role names and values, or an invalid QVariant
         *         when the row is out of range or storage is unavailable.
         */
        Q_INVOKABLE QVariant get(int row) const;

        /**
         * @brief Replaces the stored item whose immutable ID matches the source ID.
         * @param[in] item Source item whose ID selects the target; must dynamically be
         *            list_item or a derived type for the clone to succeed.
         * @return True when the ID matches and cloning succeeds; false for unavailable
         *         storage, reentrancy, null input, a missing ID, a mismatched source
         *         type, or allocation failure.
         * @note The replacement adopts the source ID and the stored item's dynamic type.
         * @pre Call on the UI thread. Notification callbacks and item destructors must not throw.
         */
        bool set(const cxx::list_item *item);

        /**
         * @brief Appends an item with a unique ID and takes exclusive ownership.
         * @param[in,out] item Item to append; successful insertion leaves this pointer empty.
         * @return True on insertion; false for unavailable storage, reentrancy, null input,
         *         a duplicate ID, or the row limit.
         * @pre Call on the UI thread. Notification callbacks must not throw.
         */
        bool append(std::unique_ptr<cxx::list_item> &&item);

        /**
         * @brief Inserts an item at a row and takes exclusive ownership.
         * @param[in] row Zero-based insertion row in [0, count()].
         * @param[in,out] item Item to insert; successful insertion leaves this pointer empty.
         * @return True on insertion; false for unavailable storage, reentrancy, null input,
         *         an out-of-range row, a duplicate ID, or the row limit.
         * @pre Call on the UI thread. Notification callbacks must not throw.
         */
        bool insert(int row, std::unique_ptr<cxx::list_item> &&item);

        /**
         * @brief Moves a contiguous range of rows within the same parent.
         * @param[in] from First source row.
         * @param[in] to Destination row of the range.
         * @param[in] count Number of rows to move.
         * @return True when the range is already in place or the move succeeds; false
         *         for unavailable storage, reentrancy, or an invalid range.
         */
        Q_INVOKABLE bool move(int from, int to, int count);

        /**
         * @brief Removes a contiguous range of rows.
         * @param[in] row First row to remove.
         * @param[in] count Number of rows to remove.
         * @return True on removal; false for unavailable storage, reentrancy,
         *         or an invalid range.
         */
        Q_INVOKABLE bool remove(int row, int count);

        /**
         * @brief Destroys all items and resets model indexes through reset notifications.
         * @details Does nothing when both containers are empty, storage is unavailable,
         *          or a modification is already in progress.
         * @pre Call on the UI thread. Notification callbacks and item destructors must not throw.
         */
        Q_INVOKABLE void clear();

    Q_SIGNALS:
        /** @brief Emitted after an operation changes the number of rows. */
        void countChanged();

	protected:
        /**
         * @brief Returns a mutable item pointer for fast typed access.
         * @param[in] row Zero-based row to read.
         * @return Non-owning item pointer, or nullptr for an invalid row.
         */
        cxx::list_item *itemAt(int row);

        /**
         * @brief Returns a const item pointer for fast typed access.
         * @param[in] row Zero-based row to read.
         * @return Non-owning const item pointer, or nullptr for an invalid row.
         */
        const cxx::list_item *itemAt(int row) const;

        /**
         * @brief Constructs the Qt model base and transfers private implementation ownership to Object.
         * @param[in] dd Private implementation to take exclusive ownership of, or nullptr.
         * @param[in] parent Parent passed to QAbstractListModel, or nullptr for no parent.
         * @pre A non-null dd must point to a dynamically allocated object that is not
         *      already owned by another object.
         * @note The caller must not delete dd after ownership is transferred.
         *       A null dd leaves the model without application-specific private storage.
         */
        AbstractListModel(AbstractListModelPrivate *dd, QObject *parent = nullptr);
	};
}

#endif // ABSTRACTLISTMODEL_H
