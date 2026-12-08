/**
 * @file i18nset.h
 * @brief Generic runtime language switching service exposed to QML.
 */

#ifndef QUICKKIT_I18NSET_H
#define QUICKKIT_I18NSET_H

#include <QObject>
#include <QString>
#include <QStringList>
#include <QTranslator>
#include <QtQml/qqml.h>

namespace QuickKit
{
    /**
     * @brief Owns the active translator and exposes locale control to QML.
     * @details The application supplies supported locales, the default locale, and
     *          a QM path template containing %1 as the locale placeholder. This keeps
     *          the service independent from application-specific names and catalogs.
     */
    class I18nSet : public QObject
    {
        Q_OBJECT
        QML_ELEMENT
        QML_SINGLETON
        Q_DISABLE_COPY_MOVE(I18nSet)

        Q_PROPERTY(QStringList availableLocales READ availableLocales NOTIFY availableLocalesChanged)
        Q_PROPERTY(QString currentLocale READ currentLocale NOTIFY currentLocaleChanged)
        Q_PROPERTY(int revision READ revision NOTIFY languageChanged)

    public:
        /** @brief Constructs the generic language service. */
        explicit I18nSet(QObject *parent = nullptr);

        /** @brief Removes the active translator on destruction. */
        ~I18nSet() override;

        /**
         * @brief Initializes the service with application-provided configuration.
         * @param[in] locales Supported locale codes.
         * @param[in] defaultLocale Locale activated during initialization.
         * @param[in] qmPathTemplate Resource path template containing %1 for the locale.
         * @return True when initialization succeeds.
         */
        Q_INVOKABLE bool initialize(const QStringList &locales,
                                    const QString &defaultLocale,
                                    const QString &qmPathTemplate);

        /**
         * @brief Switches to the requested locale and refreshes QML bindings.
         * @param[in] localeName Locale code selected by the application.
         * @return True when the locale was activated; false on invalid or missing data.
         */
        Q_INVOKABLE bool setLocale(const QString &localeName);

        /** @brief Returns all configured locale codes. */
        QStringList availableLocales() const;

        /** @brief Returns the active locale code. */
        QString currentLocale() const;

        /** @brief Returns the revision incremented after every successful switch. */
        int revision() const;

    signals:
        /** @brief Emitted after the configured locale list changes. */
        void availableLocalesChanged();

        /** @brief Emitted after the active locale code changes. */
        void currentLocaleChanged();

        /** @brief Emitted after QML bindings must be refreshed. */
        void languageChanged(int revision);

    private:
        QTranslator m_translator;
        QStringList m_availableLocales;
        QString m_qmPathTemplate;
        QString m_currentLocale;
        int m_revision;
    };
}

#endif // QUICKKIT_I18NSET_H
