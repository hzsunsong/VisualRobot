/**
 * @file themeset.cpp
 * @brief ThemeSet facade implementation.
 */

#include <QDebug>

#include "QuickTheme/themeset.h"
#include "QuickTheme/tokenresolver.h"

namespace
{
    QuickTheme::ValidationReport withSource(const QuickTheme::ValidationReport &report, const QString &source)
    {
        auto result{QuickTheme::ValidationReport{}};
        for (const auto &error : report.errors) {
            result.errors << QuickTheme::ThemeError{source, error.path, error.message};
        }
        for (const auto &warning : report.warnings) {
            result.warnings << QuickTheme::ThemeError{source, warning.path, warning.message};
        }
        return result;
    }

    QuickTheme::ThemeError firstError(const QuickTheme::ValidationReport &report)
    {
        return report.errors.isEmpty() ? QuickTheme::ThemeError{} : report.errors.first();
    }
}

namespace QuickTheme
{
    ThemeSet::ThemeSet(QObject *parent)
        :QObject{parent},
        m_revision{0}
    {
        initialize();
    }

    QString ThemeSet::currentThemeName() const
    {
        return m_currentThemeName;
    }

    QStringList ThemeSet::availableThemes() const
    {
        return m_store.names();
    }

    int ThemeSet::revision() const
    {
        return m_revision;
    }

    QVariant ThemeSet::token(const QString &path)
    {
        return token(path, QVariant{});
    }

    QVariant ThemeSet::token(const QString &path, const QVariant &fallback)
    {
        if (path.isEmpty()) {
            warnOnce(QStringLiteral("<empty>"), QStringLiteral("Token path is empty."));
            return fallback.isValid() ? fallback : QVariant{QString{}};
        }

        const auto found{m_table.find(path)};
        if (found.has_value()) {
            const auto layer{m_table.sourceLayer(path)};
            if (layer.has_value() && TokenLayer::Primitive == *layer) {
                warnOnce(path, QStringLiteral("A control is consuming a primitive token directly."));
            }
            return *found;
        }

        const auto resolved{fallback.isValid() ? fallback : m_fallback.defaultValue(path)};
        warnOnce(path, QStringLiteral("Unresolved token path; fallback value returned."));
        return resolved.isValid() ? resolved : QVariant{QString{}};
    }

    bool ThemeSet::setTheme(const QString &name)
    {
        const auto candidate{m_store.find(name)};
        if (!candidate.has_value()) {
            reportError(ThemeError{QString{}, name, QStringLiteral("Theme is not registered.")});
            return false;
        }

        const auto table{TokenTable{*candidate}};
        commit(*candidate, table);
        return true;
    }

    bool ThemeSet::loadThemeFile(const QString &source, bool overwrite)
    {
        const auto loadResult{m_loader.load(source)};
        if (!loadResult.ok) {
            reportError(loadResult.error);
            return false;
        }

        const auto ingestResult{ingest(loadResult.value, source, overwrite)};
        if (!ingestResult.ok) {
            reportError(ingestResult.error);
            return false;
        }

        emit availableThemesChanged();
        return setTheme(ingestResult.value);
    }

    void ThemeSet::toggleDarkLight()
    {
        if (QStringLiteral("Dark Modern") == m_currentThemeName) {
            setTheme(QStringLiteral("Light Modern"));
            return;
        }

        setTheme(QStringLiteral("Dark Modern"));
    }

    void ThemeSet::initialize()
    {
        const auto builtInSources{QStringList{
            QStringLiteral(":/QuickTheme/themes/dark_modern.theme"),
            QStringLiteral(":/QuickTheme/themes/dark_plus.theme"),
            QStringLiteral(":/QuickTheme/themes/light_modern.theme"),
            QStringLiteral(":/QuickTheme/themes/light_plus.theme")}};

        for (const auto &source : builtInSources) {
            const auto loadResult{m_loader.load(source)};
            if (!loadResult.ok) {
                reportError(loadResult.error);
                continue;
            }

            const auto ingestResult{ingest(loadResult.value, source, false)};
            if (!ingestResult.ok) reportError(ingestResult.error);
        }

        if (m_store.names().isEmpty()) {
            applyFallback();
            return;
        }

        if (!setTheme(QStringLiteral("Dark Modern"))) {
            const auto firstTheme{m_store.names().first()};
            setTheme(firstTheme);
        }
    }

    void ThemeSet::reportError(const ThemeError &error)
    {
        const auto message{QStringLiteral("QuickTheme error [%1:%2]: %3")
                               .arg(error.source, error.path, error.message)};
        qWarning().noquote() << message;
        emit errorOccurred(error.source, error.path, error.message);
    }

    void ThemeSet::warnOnce(const QString &path, const QString &message)
    {
        if (m_reportedWarnings.contains(path)) return;
        m_reportedWarnings.insert(path);

        const auto text{QStringLiteral("QuickTheme warning [%1]: %2").arg(path, message)};
        qWarning().noquote() << text;
        emit warningOccurred(path, message);
    }

    void ThemeSet::applyFallback()
    {
        const auto &fallbackTheme{m_fallback.theme()};
        const auto insertResult{m_store.insert(fallbackTheme, true)};
        if (!insertResult.ok) reportError(insertResult.error);

        const auto table{TokenTable{fallbackTheme}};
        commit(fallbackTheme, table);
        emit availableThemesChanged();
    }

    void ThemeSet::commit(const ResolvedTheme &theme, const TokenTable &table)
    {
        const auto nameChanged{theme.name != m_currentThemeName};

        m_currentThemeName = theme.name;
        m_table = table;
        ++m_revision;

        if (nameChanged) emit currentThemeNameChanged();
        emit tokensChanged();
    }

    ThemeResult<QString> ThemeSet::ingest(const QByteArray &bytes, const QString &source, bool overwrite)
    {
        const auto rawResult{m_parser.parse(bytes, source)};
        if (!rawResult.ok) return ThemeResult<QString>::failure(rawResult.error);

        const auto rawReport{withSource(m_validator.validateRaw(rawResult.value), source)};
        if (!rawReport.valid()) return ThemeResult<QString>::failure(firstError(rawReport));
        for (const auto &warning : rawReport.warnings) {
            emit warningOccurred(warning.path, warning.message);
        }

        const auto scope{TokenScope{rawResult.value.primitive, rawResult.value.semantic, rawResult.value.component}};
        const auto resolver{TokenResolver{scope}};
        const auto resolvedResult{resolver.resolve(rawResult.value)};
        if (!resolvedResult.ok) {
            auto error{resolvedResult.error};
            error.source = source;
            return ThemeResult<QString>::failure(error);
        }

        const auto resolvedReport{withSource(m_validator.validateResolved(resolvedResult.value), source)};
        if (!resolvedReport.valid()) return ThemeResult<QString>::failure(firstError(resolvedReport));
        for (const auto &warning : resolvedReport.warnings) {
            emit warningOccurred(warning.path, warning.message);
        }

        const auto insertResult{m_store.insert(resolvedResult.value, overwrite)};
        if (!insertResult.ok) return ThemeResult<QString>::failure(insertResult.error);

        return ThemeResult<QString>::success(resolvedResult.value.name);
    }
}
