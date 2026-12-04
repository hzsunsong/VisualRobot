/**
 * @file themeset.h
 * @brief QML singleton facade that orchestrates theme loading and token lookup.
 */

#ifndef QUICKTHEME_THEMESET_H
#define QUICKTHEME_THEMESET_H

#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariant>
#include <QtQml/qqml.h>

#include "QuickTheme/theme_types.h"
#include "QuickTheme/themefallbackprovider.h"
#include "QuickTheme/themefileloader.h"
#include "QuickTheme/themeparser.h"
#include "QuickTheme/themestore.h"
#include "QuickTheme/tokentable.h"
#include "QuickTheme/tokenvalidator.h"

namespace QuickTheme
{
    /** @brief Exposes theme operations and token lookup to QuickTheme.qml. */
    class ThemeSet : public QObject
    {
        Q_OBJECT
        QML_ELEMENT
        QML_SINGLETON

        Q_PROPERTY(QString currentThemeName READ currentThemeName NOTIFY currentThemeNameChanged)
        Q_PROPERTY(QStringList availableThemes READ availableThemes NOTIFY availableThemesChanged)
        Q_PROPERTY(int revision READ revision NOTIFY tokensChanged)

    public:
        explicit ThemeSet(QObject *parent = nullptr);

        /** @brief Returns the active theme name. */
        QString currentThemeName() const;

        /** @brief Returns all registered theme names. */
        QStringList availableThemes() const;

        /** @brief Returns the token-table revision used by QML bindings. */
        int revision() const;

        /** @brief Resolves a token with the final fallback value. */
        Q_INVOKABLE QVariant token(const QString &path);

        /** @brief Resolves a token with a caller-supplied fallback value. */
        Q_INVOKABLE QVariant token(const QString &path, const QVariant &fallback);

        /** @brief Switches to a registered theme. */
        Q_INVOKABLE bool setTheme(const QString &name);

        /** @brief Loads a .theme file; existing names require overwrite = true. */
        Q_INVOKABLE bool loadThemeFile(const QString &source, bool overwrite = false);

        /** @brief Switches between the built-in Dark and Light themes. */
        Q_INVOKABLE void toggleDarkLight();

    signals:
        void currentThemeNameChanged();
        void availableThemesChanged();
        void tokensChanged();
        void errorOccurred(const QString &source, const QString &path, const QString &message);
        void warningOccurred(const QString &path, const QString &message);

    private:
        void initialize();
        void reportError(const ThemeError &error);
        void warnOnce(const QString &path, const QString &message);
        void applyFallback();
        void commit(const ResolvedTheme &theme, const TokenTable &table);

        ThemeResult<QString> ingest(const QByteArray &bytes, const QString &source, bool overwrite);

        ThemeFileLoader m_loader;
        ThemeJsonParser m_parser;
        TokenValidator m_validator;
        ThemeStore m_store;
        FallbackThemeProvider m_fallback;
        TokenTable m_table;
        QString m_currentThemeName;
        QSet<QString> m_reportedWarnings;
        int m_revision;
    };
}

#endif // QUICKTHEME_THEMESET_H
