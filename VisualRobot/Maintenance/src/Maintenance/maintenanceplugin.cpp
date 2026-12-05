/**
 * @file maintenanceplugin.cpp
 * @brief Maintenance plugin metadata, context binding, and page creation.
 */

#include "Ui/ui_def.h"
#include "maintenanceplugin.h"

namespace
{
    static constexpr auto PLUGIN_ID{"MaintenancePlugin"};
}

QString Maintenance::MaintenancePlugin::id() const
{
    return PLUGIN_ID;
}

Ui::UiDescriptor Maintenance::MaintenancePlugin::descriptor() const
{
    return Ui::UiDescriptor{QObject::tr("Maintenance"),
                            "qrc:/Maintenance/image/maintenance.svg",
                            ""};
}

int Maintenance::MaintenancePlugin::initial(const Ui::Context *context)
{
    UiBase::ApplicationPlugin::context(context);

    return static_cast<int>(Ui::ErrorCode::NoError);
}

QQmlComponent *Maintenance::MaintenancePlugin::qmlComponent() const
{
    return UiBase::ApplicationPlugin::qmlComponent("qrc:/Maintenance/qml/Main.qml");
}

int Maintenance::MaintenancePlugin::cleanup()
{
    return static_cast<int>(Ui::ErrorCode::NoError);
}
