/**
 * @file uidescriptor.h
 * @brief Display metadata carried by application UI plugins.
 */

#ifndef UIDESCRIPTOR_H
#define UIDESCRIPTOR_H
#include <QString>

namespace Ui
{
    /**
     * @brief Describes how an application UI plugin is presented in the host UI.
     * @details These values are display data only; plugin identity and registration use IApplicationPlugin::id().
     */
    struct UiDescriptor
    {
        /** @brief Localized label shown in the host navigation UI. */
        QString name;
        /** @brief Resource or file URL of the icon shown in the host navigation UI. */
        QString icon;
        /** @brief Localized description shown for the plugin. */
        QString description;
    };
}

#endif // UIDESCRIPTOR_H
