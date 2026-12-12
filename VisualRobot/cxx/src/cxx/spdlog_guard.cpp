/**
 * @file spdlog_guard.cpp
 * @brief Asynchronous console and file logging setup, message dispatch, and shutdown.
 */

#include <algorithm>
#include <iostream>
#include <new>
#include "spdlog/async.h"
#include "spdlog/details/fmt_helper.h"
#include "spdlog/pattern_formatter.h"
#include "spdlog/sinks/stdout_color_sinks.h"
#include "spdlog/sinks/basic_file_sink.h"
#include "cxx/date_time.h"
#include "spdlog_guard.h"

namespace
{
    static constexpr auto LOG_QUEUE_SIZE{8192};
    static constexpr auto LOG_THREAD_COUNT{1};
    static constexpr auto LOGGER_NAME{"spdlog"};
    static constexpr auto LOG_DIR{"log/"};
    static constexpr auto LOG_FILENAME_SUFFIX{".log"};
    static constexpr auto LOG_PATTERN{"[%Y-%m-%d %H:%M:%S.%e] [thread: %t] [%^%Q%$] [%!:%#] %W"};
    static constexpr auto AUDIT_MARKER{"\x01" "AUDIT" "\x01"};

    std::size_t audit_marker_size()
    {
        return std::char_traits<char>::length(AUDIT_MARKER);
    }

    bool is_audit_message(const spdlog::string_view_t &payload)
    {
        const auto marker_size{audit_marker_size()};
        return payload.size() >= marker_size &&
               std::equal(AUDIT_MARKER, AUDIT_MARKER + marker_size, payload.data());
    }

    class audit_level_formatter final : public spdlog::custom_flag_formatter
    {
    public:
        std::unique_ptr<spdlog::custom_flag_formatter> clone() const override
        {
            const auto cloned{new (std::nothrow) audit_level_formatter{*this}};
            return std::unique_ptr<spdlog::custom_flag_formatter>{cloned};
        }

        void format(const spdlog::details::log_msg &msg, const std::tm &, spdlog::memory_buf_t &dest) override
        {
            try
            {
                if (is_audit_message(msg.payload))
                {
                    spdlog::details::fmt_helper::append_string_view(spdlog::string_view_t{"audit", 5}, dest);
                    return;
                }
                spdlog::details::fmt_helper::append_string_view(spdlog::level::to_string_view(msg.level), dest);
            }
            catch (const std::exception &e)
            {
                std::cerr << "format the audit level failed!std error:" << e.what() << std::endl;
            }
            catch (...)
            {
                std::cerr << "format the audit level failed!unknown error!" << std::endl;
            }
        }
    };

    class audit_payload_formatter final : public spdlog::custom_flag_formatter
    {
    public:
        std::unique_ptr<spdlog::custom_flag_formatter> clone() const override
        {
            const auto cloned{new(std::nothrow) audit_payload_formatter{*this}};
            return std::unique_ptr<spdlog::custom_flag_formatter>{cloned};
        }

        void format(const spdlog::details::log_msg &msg, const std::tm &, spdlog::memory_buf_t &dest) override
        {
            try
            {
                auto payload{msg.payload};
                if (is_audit_message(payload))
                {
                    const auto marker_size{audit_marker_size()};
                    payload = spdlog::string_view_t{payload.data() + marker_size, payload.size() - marker_size};
                }
                spdlog::details::fmt_helper::append_string_view(payload, dest);
            }
            catch (const std::exception &e)
            {
                std::cerr << "format the audit payload failed!std error:" << e.what() << std::endl;
            }
            catch (...)
            {
                std::cerr << "format the audit payload failed!unknown error!" << std::endl;
            }
        }
    };
}

cxx::spdlog_guard::~spdlog_guard()
{
    cleanup();
}

void cxx::spdlog_guard::initial(const std::string &filename_prefix, const std::optional<int> &log_level)
{
    try
    {
        std::string log_filename{LOG_DIR};
        log_filename += filename_prefix;
        log_filename += "_";
        log_filename += cxx::date_time::current(cxx::date_time::precision::millisecond, "%Y%m%d_%H%M%S");
        log_filename += std::string{LOG_FILENAME_SUFFIX};
        spdlog::init_thread_pool(LOG_QUEUE_SIZE, LOG_THREAD_COUNT);
        const auto console_sink{std::make_shared<spdlog::sinks::stdout_color_sink_mt>()};
        const auto file_sink{std::make_shared<spdlog::sinks::basic_file_sink_mt>(log_filename)};
        std::vector<spdlog::sink_ptr> sinks{console_sink, file_sink};
        const auto logger{std::make_shared<spdlog::async_logger>(LOGGER_NAME, sinks.cbegin(), sinks.cend(), spdlog::thread_pool())};
        spdlog::register_logger(logger);
        spdlog::set_default_logger(logger);

        if (!log_level)
        {
            spdlog::set_level(spdlog::level::info);
            spdlog::flush_on(spdlog::level::info);
        }
        else
        {
            const auto log_level_t{static_cast<spdlog::level::level_enum>(*log_level)};
            spdlog::set_level(log_level_t);
            spdlog::flush_on(log_level_t);
        }

        std::unique_ptr<spdlog::pattern_formatter> formatter{new (std::nothrow) spdlog::pattern_formatter};

        if (!formatter)
        {
            std::cerr << "initial the spdlog failed!pattern formatter allocation failed." << std::endl;
            return;
        }

        formatter->add_flag<audit_level_formatter>('Q');
        formatter->add_flag<audit_payload_formatter>('W');
        formatter->set_pattern(LOG_PATTERN);
        logger->set_formatter(std::move(formatter));
    }
    catch (const spdlog::spdlog_ex &ex)
    {
        std::cerr << "initial the spdlog failed!spdlog error:" << ex.what() << std::endl;
    }
    catch (const std::exception &e)
    {
        std::cerr << "initial the spdlog failed!std error:" << e.what() << std::endl;
    }
    catch (...)
    {
        std::cerr << "initial the spdlog failed!unknown error!" << std::endl;
    }
}

void cxx::spdlog_guard::log(spdlog::level::level_enum log_level, const std::string &message)
{
    try
    {
        spdlog::log(log_level, "{}", message);
    }
    catch (const std::exception &e)
    {
        std::cerr << "log failed!std error:" << e.what() << std::endl;
    }
    catch (...)
    {
        std::cerr << "log failed!unknown error!" << std::endl;
    }
}

void cxx::spdlog_guard::log(spdlog::source_loc source,
                            spdlog::level::level_enum log_level,
                            const std::string &message)
{
    try
    {
        spdlog::log(source, log_level, "{}", message);
    }
    catch (const std::exception &e)
    {
        std::cerr << "log failed!std error:" << e.what() << std::endl;
    }
    catch (...)
    {
        std::cerr << "log failed!unknown error!" << std::endl;
    }
}

void cxx::spdlog_guard::audit_log(spdlog::source_loc source, const std::string &message)
{
    try
    {
        spdlog::log(source, spdlog::level::info, "{}{}", AUDIT_MARKER, message);
    }
    catch (const std::exception &e)
    {
        std::cerr << "audit log failed!std error:" << e.what() << std::endl;
    }
    catch (...)
    {
        std::cerr << "audit log failed!unknown error!" << std::endl;
    }
}

void cxx::spdlog_guard::cleanup()
{
    spdlog::flush_all();
    spdlog::shutdown();
}