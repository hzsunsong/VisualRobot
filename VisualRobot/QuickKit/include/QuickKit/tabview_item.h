/**
 * @file tabview_item.h
 * @brief Strongly typed item used by tab view models.
 */

#ifndef QUICKKIT_TABVIEW_ITEM_H
#define QUICKKIT_TABVIEW_ITEM_H
#include <memory>
#include <QString>
#include <QQmlComponent>
#include "cxx/list_item.h"

namespace QuickKit
{
    /**
     * @brief Represents one navigation item in a tab view model.
     * @note The inherited name field stores the tab text, avoiding a duplicate text member.
     * @note The page pointer is non-owning because the QML engine owns QQmlComponent instances.
     */
    struct TabViewItem : public cxx::list_item
    {
        bool isSeparator{false};
        bool isClosable{false};
        QString icon;
        QQmlComponent *page{nullptr};

        /**
         * @brief Creates an owning copy of a compatible source item.
         * @param[in] src Source item; must dynamically be TabViewItem.
         * @return Owning copy including derived fields, or empty for invalid input or
         *         a mismatched dynamic type.
         * @note The copy keeps the source ID so the model's ID index remains valid.
         */
        std::unique_ptr<cxx::item> clone(const cxx::item *src) const override;
    };
}

#endif // QUICKKIT_TABVIEW_ITEM_H
