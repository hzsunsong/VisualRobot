/**
 * @file homeplugin.cpp
 * @brief Home plugin metadata, context binding, and page creation.
 */

#include "Ui/ui_def.h"
#include "homeplugin.h"

namespace
{
    static constexpr auto PLUGIN_ID{"HomePlugin"};
}

QString Home::HomePlugin::id() const
{
    return PLUGIN_ID;
}

Ui::UiDescriptor Home::HomePlugin::descriptor() const
{
    return Ui::UiDescriptor{QObject::tr("Home"),
                            "qrc:/Home/image/home.jpg",
                            ""};
}

int Home::HomePlugin::initial(const Ui::Context *context)
{
    UiBase::ApplicationPlugin::context(context);

    return static_cast<int>(Ui::ErrorCode::NoError);
}

QQmlComponent *Home::HomePlugin::qmlComponent() const
{
    return UiBase::ApplicationPlugin::qmlComponent("qrc:/Home/qml/Main.qml");
}

int Home::HomePlugin::cleanup()
{
    return static_cast<int>(Ui::ErrorCode::NoError);
}
