/**
 * @file mapplugin.cpp
 * @brief Map plugin metadata, context binding, and page creation.
 */

#include "Ui/ui_def.h"
#include "mapplugin.h"

namespace
{
    static constexpr auto PLUGIN_ID{"MapPlugin"};
}

QString Map::MapPlugin::id() const
{
    return PLUGIN_ID;
}

Ui::UiDescriptor Map::MapPlugin::descriptor() const
{
    return Ui::UiDescriptor{QObject::tr("Map"),
                            "qrc:/Map/image/map.svg",
                            ""};
}

int Map::MapPlugin::initial(const Ui::Context *context)
{
    UiBase::ApplicationPlugin::context(context);

    return static_cast<int>(Ui::ErrorCode::NoError);
}

QQmlComponent *Map::MapPlugin::qmlComponent() const
{
    return UiBase::ApplicationPlugin::qmlComponent("qrc:/Map/qml/Main.qml");
}

int Map::MapPlugin::cleanup()
{
    return static_cast<int>(Ui::ErrorCode::NoError);
}
