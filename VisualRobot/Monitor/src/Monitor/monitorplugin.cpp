/**
 * @file monitorplugin.cpp
 * @brief Monitor plugin metadata, context binding, and page creation.
 */

#include "Ui/ui_def.h"
#include "monitorplugin.h"

namespace
{
    static constexpr auto PLUGIN_ID{"MonitorPlugin"};
}

QString Monitor::MonitorPlugin::id() const
{
    return PLUGIN_ID;
}

Ui::UiDescriptor Monitor::MonitorPlugin::descriptor() const
{
    return Ui::UiDescriptor{QObject::tr("Monitor"),
                            "qrc:/Monitor/image/monitor.svg",
                            ""};
}

int Monitor::MonitorPlugin::initial(const Ui::Context *context)
{
    UiBase::ApplicationPlugin::context(context);

    return static_cast<int>(Ui::ErrorCode::NoError);
}

QQmlComponent *Monitor::MonitorPlugin::qmlComponent() const
{
    return UiBase::ApplicationPlugin::qmlComponent("qrc:/Monitor/qml/Main.qml");
}

int Monitor::MonitorPlugin::cleanup()
{
    return static_cast<int>(Ui::ErrorCode::NoError);
}
