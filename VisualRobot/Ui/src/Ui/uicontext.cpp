/**
 * @file uicontext.cpp
 * @brief Non-owning plugin registration with duplicate-id protection.
 */

#include "uicontext.h"

void Ui::UiContext::registerPlugin(const QString &id, const IApplicationPlugin *applicationPlugin)
{
    if (m_applicationPlugins.contains(id)) return;

    m_applicationPlugins.insert(id, const_cast<IApplicationPlugin *>(applicationPlugin));
}

void Ui::UiContext::unregisterPlugin(const QString &id)
{
    if (!m_applicationPlugins.contains(id)) return;

    m_applicationPlugins.remove(id);
}
