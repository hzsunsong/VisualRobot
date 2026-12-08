/**
 * @file i18nset.cpp
 * @brief Implements generic translation loading and QML retranslation.
 */

#include <QCoreApplication>
#include <QLocale>
#include <QQmlEngine>
#include "QuickKit/i18nset.h"

QuickKit::I18nSet::I18nSet(QObject *parent)
    :QObject{parent},
    m_revision{0}
{
}

QuickKit::I18nSet::~I18nSet()
{
    QCoreApplication::removeTranslator(&m_translator);
}

bool QuickKit::I18nSet::initialize(const QStringList &locales,
                                   const QString &defaultLocale,
                                   const QString &qmPathTemplate)
{
    if (locales.isEmpty() || defaultLocale.isEmpty()) return false;

    if (!qmPathTemplate.contains(QStringLiteral("%1"))) return false;

    QCoreApplication::removeTranslator(&m_translator);
    m_availableLocales = locales;
    m_qmPathTemplate = qmPathTemplate;
    m_currentLocale.clear();
    m_revision = 0;

    emit availableLocalesChanged();

    return setLocale(defaultLocale);
}

bool QuickKit::I18nSet::setLocale(const QString &localeName)
{
    if (!m_availableLocales.contains(localeName)) return false;

    if (!m_currentLocale.isEmpty() && m_currentLocale == localeName) return true;

    const auto previousLocale{m_currentLocale};

    QCoreApplication::removeTranslator(&m_translator);

    if (!m_translator.load(m_qmPathTemplate.arg(localeName)))
    {
        if (!previousLocale.isEmpty() && m_translator.load(m_qmPathTemplate.arg(previousLocale)))
        {
            QCoreApplication::installTranslator(&m_translator);
        }

        if (!previousLocale.isEmpty()) QLocale::setDefault(QLocale(previousLocale));

        return false;
    }

    QCoreApplication::installTranslator(&m_translator);
    QLocale::setDefault(QLocale(localeName));
    m_currentLocale = localeName;
    ++m_revision;

    if (const auto engine{qmlEngine(this)}) engine->retranslate();

    emit currentLocaleChanged();
    emit languageChanged(m_revision);

    return true;
}

QStringList QuickKit::I18nSet::availableLocales() const
{
    return m_availableLocales;
}

QString QuickKit::I18nSet::currentLocale() const
{
    return m_currentLocale;
}

int QuickKit::I18nSet::revision() const
{
    return m_revision;
}
