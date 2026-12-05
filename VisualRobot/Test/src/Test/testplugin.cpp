/**
 * @file testplugin.cpp
 * @brief Test plugin metadata, context binding, and page creation.
 */

#include "Ui/ui_def.h"
#include "testplugin.h"

namespace
{
    static constexpr auto PLUGIN_ID{"TestPlugin"};
}

QString Test::TestPlugin::id() const
{
    return PLUGIN_ID;
}

Ui::UiDescriptor Test::TestPlugin::descriptor() const
{
    return Ui::UiDescriptor{QObject::tr("Test"),
                            "qrc:/Test/image/test.svg",
                            ""};
}

int Test::TestPlugin::initial(const Ui::Context *context)
{
    UiBase::ApplicationPlugin::context(context);

    return static_cast<int>(Ui::ErrorCode::NoError);
}

QQmlComponent *Test::TestPlugin::qmlComponent() const
{
    return UiBase::ApplicationPlugin::qmlComponent("qrc:/Test/qml/Main.qml");
}

int Test::TestPlugin::cleanup()
{
    return static_cast<int>(Ui::ErrorCode::NoError);
}
