/**
 * @file SvgIcon.qml
 * @brief Reusable icon item that renders theme-aware SVG sources.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QuickTheme 1.0

Item {
    id: root

    /** @brief Resource path of the SVG icon, for example qrc:/QuickKit/image/file.svg. */
    property string source: ""

    /** @brief Requested raster size passed to the themed SVG image provider. */
    property size sourceSize: Qt.size(24, 24)

    /** @brief Optional role/color overrides merged over the theme defaults. */
    property var roles: ({})

    /** @brief PreserveAspectFit by default; forwarded to the internal Image. */
    property int fillMode: Image.PreserveAspectFit

    /** @brief Controls asynchronous decoding of the generated image. */
    property bool asynchronous: false

    /** @brief Controls Qt Quick image caching for the generated URL. */
    property bool cache: true

    /** @brief Controls smooth scaling of the generated image. */
    property bool smooth: true

    implicitWidth: root.sourceSize.width
    implicitHeight: root.sourceSize.height

    Image {
        anchors.fill: parent
        source: __private.resolvedSource
        sourceSize {
            width: root.sourceSize.width
            height: root.sourceSize.height
        }
        fillMode: root.fillMode
        asynchronous: root.asynchronous
        cache: root.cache
        smooth: root.smooth
    }

    QtObject {
        id: __private

        /** @brief Fully resolved image:// URL including the sorted role/color query. */
        readonly property string resolvedSource: __private.buildIconUrl()

        /** @brief Theme colors merged with caller-provided role overrides. */
        readonly property var effectiveRoles: {
            const merged = {
                fg: QuickTheme.token("svg.fg", QuickTheme.token("color.onSurfaceVariant")),
                accent: QuickTheme.token("svg.accent", QuickTheme.token("color.primary")),
                surface: QuickTheme.token("svg.surface", QuickTheme.token("color.surfaceContainer")),
                muted: QuickTheme.token("svg.muted", QuickTheme.token("color.outline"))
            };

            const overrides = root.roles;
            if (overrides) {
                const keys = Object.keys(overrides);
                for (let index = 0; index < keys.length; ++index) {
                    merged[keys[index]] = overrides[keys[index]];
                }
            }

            return merged;
        }

        /**
         * @brief Removes qrc/resource prefixes before the path is encoded into the URL.
         * @param[in] value Raw icon source path.
         * @return Provider-relative resource path.
         */
        function normalizePath(value : string) : string {
            let path = String(value || "");
            path = path.replace(/^qrc:\//, "");
            return path.replace(/^:\//, "");
        }

        /**
         * @brief Builds a deterministic image provider URL for the active theme colors.
         * @return Encoded image:// URL, or an empty string when no source is set.
         */
        function buildIconUrl() : string {
            const path = __private.normalizePath(root.source);
            if (!path) return "";

            const roles = __private.effectiveRoles;
            const keys = Object.keys(roles).sort();
            const query = keys.map(function(key) {
                return encodeURIComponent(key) + "=" + encodeURIComponent(String(roles[key]));
            }).join("&");

            const encodedPath = encodeURIComponent(path);
            return "image://themedicon/" + encodedPath + (query ? "?" + query : "");
        }
    }
}
