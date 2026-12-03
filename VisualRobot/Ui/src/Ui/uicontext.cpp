/**
 * @file uicontext.cpp
 * @brief Non-owning plugin registration with duplicate-id protection.
 */

#include "uicontext.h"

bool Ui::UiContext::registerPlugin(const QString &id, const IApplicationPlugin *applicationPlugin)
{
    if (id.isEmpty() || !applicationPlugin) return false;

    if (m_applicationPlugins.contains(id)) return false;

    m_applicationPlugins.insert(id, const_cast<IApplicationPlugin *>(applicationPlugin));

    return true;
}

void Ui::UiContext::unregisterPlugin(const QString &id)
{
    if (!m_applicationPlugins.contains(id)) return;

    m_applicationPlugins.remove(id);
}
