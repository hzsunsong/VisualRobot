/**
 * @file main.cpp
 * @brief Logging initialization and the Qt Quick application entry point.
 */

#include <string>
#include <QString>
#include <QtGlobal>
#include <QDebug>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include "spdlog/spdlog.h"
#include "cxx/cxx_def.h"
#include "cxx/logger.h"
#include "application.h"

namespace
{
    static constexpr auto APP_NAME{"VisualRobot"};

    /**
     * @brief Handles Qt messages by forwarding Qt and QML diagnostics to spdlog.
     * @param[in] type Severity reported by Qt.
     * @param[in] context Source context supplied by Qt, including file and line when available.
     * @param[in] message Diagnostic text to forward.
     * @note Debug and info messages omit source locations to avoid hyperlink rendering in Qt Creator.
     */
    void qtMessageHandler(QtMsgType type, const QMessageLogContext &context, const QString &message)
    {
        const auto text{std::string(message.toLocal8Bit().constData())};
        const auto file{context.file ? context.file : "<unknown>"};

        switch (type)
        {
            case QtDebugMsg:
                cxx::logger::debug("[Qt] {}", text);
                break;
            case QtInfoMsg:
                cxx::logger::info("[Qt] {}", text);
                break;
            case QtWarningMsg:
                cxx::logger::warn("[Qt] {}:{} {}", file, context.line, text);
                break;
            case QtCriticalMsg:
                cxx::logger::error("[Qt] {}:{} {}", file, context.line, text);
                break;
            case QtFatalMsg:
                cxx::logger::critical("[Qt] {}:{} {}", file, context.line, text);
                break;
            default:
                cxx::logger::warn("[Qt] {}:{} {}", file, context.line, text);
                break;
        }
    }
}

/**
 * @brief Initializes logging, installs the Qt message handler, and starts the QML event loop.
 * @param[in] argc The number of process arguments.
 * @param[in] argv The process argument array.
 * @return The Qt event loop exit code, or EXIT_FAILURE if application allocation fails.
 */
int main(int argc, char *argv[])
{
    cxx::logger logger_t;

    /**
     * @brief Enables debug-level logging so QML console.log messages are written to the log file.
     */
    logger_t.initial(APP_NAME, static_cast<int>(spdlog::level::debug));
    qInstallMessageHandler(qtMessageHandler);

    /**
     * @brief Verifies that Qt debug messages are forwarded to the configured log sinks.
     */
    qDebug() << "Qt debug logging is ready";

    QGuiApplication app(argc, argv);

    QQmlApplicationEngine engine;
    const std::unique_ptr<Application::Application>
        application{new(std::nothrow) Application::Application{&engine}};

    CHECK_PTR_RETURN_VALUE(application, EXIT_FAILURE)

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);
    engine.loadFromModule("Application", "Main");

    return QGuiApplication::exec();
}
