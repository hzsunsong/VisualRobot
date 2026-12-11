/**
 * @file main.cpp
 * @brief Logging initialization and the Qt Quick application entry point.
 */

#include <string>
#include <QString>
#include <QtGlobal>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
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
        const auto function{context.function ? context.function : "UNKNOWN_FUNCTION"};
        const auto line{context.line};

        switch (type)
        {
            case QtDebugMsg:
                LOG_DEBUG("{}:{} {}", function, line, text);
                break;
            case QtInfoMsg:
                LOG_INFO("{}:{} {}", function, line, text);
                break;
            case QtWarningMsg:
                LOG_WARN("{}:{} {}", function, line, text);
                break;
            case QtCriticalMsg:
                LOG_ERROR("{}:{} {}", function, line, text);
                break;
            case QtFatalMsg:
                LOG_CRITICAL("{}:{} {}", function, line, text);
                break;
            default:
                LOG_WARN("[UNKNOWN]!!!{}:{} {}", function, line, text);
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
