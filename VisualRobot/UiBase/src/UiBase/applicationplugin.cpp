/**
 * @file applicationplugin.cpp
 * @brief Cached creation of C++-owned QML components using the shared engine.
 */

#include <QQmlEngine>
#include <QQmlComponent>
#include "cxx/cxx_def.h"
#include "Ui/context.h"
#include "applicationplugin.h"

QQmlComponent *UiBase::ApplicationPlugin::qmlComponent(const QString &url) const
{
    CHECK_PTR_RETURN_VALUE(m_context, nullptr)

    const auto qmlEngine{m_context->qmlEngine()};

    CHECK_PTR_RETURN_VALUE(qmlEngine, nullptr)

    if (m_qmlComponent) return m_qmlComponent.get();

    m_qmlComponent.reset(new(std::nothrow) QQmlComponent{qmlEngine, url});

    CHECK_PTR_RETURN_VALUE(m_qmlComponent, nullptr)

    if (QQmlComponent::Ready != m_qmlComponent->status())
    {
        qWarning() << Q_FUNC_INFO << "load the qml component failed.url:" << url
                   << ", error:" << m_qmlComponent->errorString();
        m_qmlComponent.reset();

        return nullptr;
    }

    /**
     * @brief Keeps deletion under the plugin instance instead of QML garbage collection.
     */
    QQmlEngine::setObjectOwnership(m_qmlComponent.get(), QJSEngine::CppOwnership);

    return m_qmlComponent.get();
}