/**
 * @file quickkit_def.h
 * @brief Shared definitions for QuickKit models and delegates.
 */

#ifndef QUICKKIT_QUICKKIT_DEF_H
#define QUICKKIT_QUICKKIT_DEF_H
#include <Qtx/qtx_def.h>

namespace QuickKit
{
    /**
     * @brief Derived list roles used by QuickKit models.
     * @note Values start after Qtx::ModelRole::User so base roles are never overwritten.
     */
    enum class ModelRole
    {
        IsSeparator = static_cast<int>(Qtx::ModelRole::User) + 1,
        Icon,
        Page,
        IsClosable
    };
}

#endif // QUICKKIT_QUICKKIT_DEF_H
