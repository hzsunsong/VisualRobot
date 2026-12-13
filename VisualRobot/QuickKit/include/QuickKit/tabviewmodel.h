/**
 * @file tabviewmodel.h
 * @brief QML-facing list model for tab view navigation items.
 */

#ifndef QUICKKIT_TABVIEWMODEL_H
#define QUICKKIT_TABVIEWMODEL_H
#include <memory>
#include <QVariantMap>
#include <QtQml/qqml.h>
#include "Qtx/abstractlistmodel.h"
#include "QuickKit/quickkit_def.h"
#include "QuickKit/tabview_item.h"

namespace QuickKit
{
    /**
     * @brief Exposes a strongly typed tab view item list to QML and C++ callers.
     * @details QML callers use ListModel-style dictionary methods; values are converted
     *          into TabViewItem fields immediately so no per-item QVariantMap is retained.
     * @pre Construct and access the model on the UI thread.
     */
    class TabViewModel : public Qtx::AbstractListModel
    {
        Q_OBJECT
        QML_ELEMENT

    public:
        explicit TabViewModel(QObject *parent = nullptr);

        using Qtx::AbstractListModel::append;
        using Qtx::AbstractListModel::insert;
        using Qtx::AbstractListModel::set;

        /**
         * @brief Appends an item built from a QML dictionary.
         * @param[in] dict Dictionary supplying text, isSeparator, icon, page, and isClosable.
         * @return True on insertion; false for invalid data or an active modification.
         */
        Q_INVOKABLE bool append(const QVariantMap &dict);

        /**
         * @brief Inserts an item built from a QML dictionary at a row.
         * @param[in] index Zero-based insertion row.
         * @param[in] dict Dictionary supplying text, isSeparator, icon, page, and isClosable.
         * @return True on insertion; false for invalid data, an invalid row,
         *         or an active modification.
         */
        Q_INVOKABLE bool insert(int index, const QVariantMap &dict);

        /**
         * @brief Replaces the item at a row with values from a QML dictionary.
         * @param[in] index Zero-based row to replace.
         * @param[in] dict Dictionary supplying text, isSeparator, icon, page, and isClosable.
         * @return True on replacement; false for invalid data, an invalid row,
         *         or an active modification.
         * @note The replacement keeps the existing immutable ID.
         */
        Q_INVOKABLE bool set(int index, const QVariantMap &dict);

        /**
         * @brief Updates the display text of an existing item.
         * @param[in] index Zero-based row to update.
         * @param[in] text New display text.
         * @return True when the text was applied; false for an invalid row.
         * @note Other item fields and the immutable ID are preserved.
         */
        Q_INVOKABLE bool setText(int index, const QString &text);

        /**
         * @brief Updates whether an item can be closed by its view.
         * @param[in] index Zero-based row to update.
         * @param[in] closable Whether the close action is available.
         * @return True when the flag was applied; false for an invalid row.
         * @note Other item fields and the immutable ID are preserved.
         */
        Q_INVOKABLE bool setClosable(int index, bool closable);

    protected:
        /**
         * @brief Reads base or tab-view-specific role values.
         * @param[in] index Index belonging to this model, in column zero.
         * @param[in] role Role declared by Qtx::ModelRole or QuickKit::ModelRole.
         * @return Role value, or an invalid QVariant for unsupported roles.
         */
        QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;

        /**
         * @brief Writes base or tab-view-specific role values.
         * @param[in] index Index belonging to this model, in column zero.
         * @param[in] value New role value.
         * @param[in] role Role declared by Qtx::ModelRole or QuickKit::ModelRole.
         * @return True when the role is writable and the value is applied.
         */
        bool setData(const QModelIndex &index, const QVariant &value,
                     int role = Qt::EditRole) override;

        /** @brief Maps custom roles to names used by Qt Quick delegates. */
        QHash<int, QByteArray> roleNames() const override;

    private:
        /** @brief Creates a typed item from a QML dictionary. */
        static std::unique_ptr<TabViewItem> makeItem(const QVariantMap &dict);

        /** @brief Applies a QML dictionary to an existing typed item. */
        static bool applyDict(TabViewItem *item, const QVariantMap &dict);
    };
}

#endif // QUICKKIT_TABVIEWMODEL_H
