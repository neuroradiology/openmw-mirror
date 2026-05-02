#include "grid.hpp"

#include <algorithm>
#include <cmath>
#include <string>

namespace LuaUi
{
    namespace
    {
        int parseGridLineIndex(const sol::object& value, std::string_view propertyName, std::size_t childIndex)
        {
            if (value == sol::nil)
                return 0;

            if (value.is<int>())
                return value.as<int>();

            if (value.is<double>())
            {
                const double asDouble = value.as<double>();
                if (std::trunc(asDouble) == asDouble)
                    return static_cast<int>(asDouble);
            }

            throw std::logic_error(std::string("External value \"") + std::string(propertyName)
                + "\" for grid child at index " + std::to_string(childIndex + 1) + " must be an integer or nil");
        }

        int parseGridSpan(const sol::object& value, std::string_view propertyName, std::size_t childIndex)
        {
            if (value == sol::nil)
                return 0;

            if (value.is<int>())
                return value.as<int>();

            if (value.is<double>())
            {
                const double asDouble = value.as<double>();
                if (std::trunc(asDouble) == asDouble)
                    return static_cast<int>(asDouble);
            }

            throw std::logic_error(std::string("External value \"") + std::string(propertyName)
                + "\" for grid child at index " + std::to_string(childIndex + 1) + " must be an integer or nil");
        }
    }

    void LuaGrid::initialize()
    {
        WidgetExtension::initialize();
    }

    void LuaGrid::updateTemplate()
    {
        WidgetExtension::updateTemplate();
    }

    LuaGrid::GridTrackDefinition LuaGrid::parseTrackDefinition(
        const sol::object& value, std::string_view propertyName, std::size_t index)
    {
        GridTrackDefinition def;

        if (value.is<int>())
        {
            def.mPixels = value.as<int>();
            return def;
        }

        if (value.is<double>())
        {
            const double number = value.as<double>();
            if (std::trunc(number) != number)
                throw std::logic_error(std::string("Property \"") + std::string(propertyName)
                    + "\" track at index " + std::to_string(index) + " must be an integer number or an integer fr string");
            def.mPixels = static_cast<int>(number);
            return def;
        }

        if (value.is<std::string>())
        {
            const std::string track = value.as<std::string>();
            if (track.size() < 3 || !track.ends_with("fr"))
                throw std::logic_error(std::string("Property \"") + std::string(propertyName)
                    + "\" track at index " + std::to_string(index) + " must be a number or \"Nfr\"");

            const std::string frPart = track.substr(0, track.size() - 2);
            if (frPart.empty() || !std::all_of(frPart.begin(), frPart.end(), [](unsigned char c) { return c >= '0' && c <= '9'; }))
                throw std::logic_error(std::string("Property \"") + std::string(propertyName)
                    + "\" track at index " + std::to_string(index) + " must use integer fr units (e.g. \"1fr\")");

            def.mIsFraction = true;
            def.mFr = std::stoi(frPart);
            return def;
        }

        throw std::logic_error(std::string("Property \"") + std::string(propertyName) + "\" track at index "
            + std::to_string(index) + " must be a number or \"Nfr\"");
    }

    std::vector<LuaGrid::GridTrackDefinition> LuaGrid::parseTrackTemplate(std::string_view propertyName)
    {
        const sol::object value = propertyValue(std::string(propertyName), sol::object());
        if (value == sol::nil)
            return {};

        if (!value.is<sol::table>())
            throw std::logic_error(std::string("Property \"") + std::string(propertyName) + "\" must be a table");

        const sol::table table = value.as<sol::table>();
        std::vector<GridTrackDefinition> tracks;
        tracks.reserve(table.size());
        for (size_t i = 1; i <= table.size(); ++i)
            tracks.push_back(parseTrackDefinition(table.get<sol::object>(i), propertyName, i));

        return tracks;
    }

    LuaGrid::GridChildPlacement LuaGrid::readChildPlacement(WidgetExtension* child, std::size_t index)
    {
        GridChildPlacement placement;
        placement.mWidget = child;

        const sol::object columnValue = child->externalValue<sol::object>("column", sol::nil);
        const sol::object rowValue = child->externalValue<sol::object>("row", sol::nil);
        const sol::object columnSpanValue = child->externalValue<sol::object>("columnSpan", sol::nil);
        const sol::object rowSpanValue = child->externalValue<sol::object>("rowSpan", sol::nil);

        const int column = parseGridLineIndex(columnValue, "column", index);
        const int row = parseGridLineIndex(rowValue, "row", index);
        const int columnSpan = parseGridSpan(columnSpanValue, "columnSpan", index);
        const int rowSpan = parseGridSpan(rowSpanValue, "rowSpan", index);

        placement.mHasExplicitColumn = columnValue != sol::nil;
        placement.mHasExplicitRow = rowValue != sol::nil;
        placement.mResolvedColumn = std::max(0, column - 1);
        placement.mResolvedRow = std::max(0, row - 1);
        placement.mColumnSpan = std::max(1, columnSpan + 1);
        placement.mRowSpan = std::max(1, rowSpan + 1);

        return placement;
    }

    void LuaGrid::updateProperties()
    {
        mGap = propertyValue("gap", 0);
        mRowGap = propertyValue("rowGap", 0);
        mColumnGap = propertyValue("columnGap", 0);
        mTemplateColumns = parseTrackTemplate("templateColumns");
        mTemplateRows = parseTrackTemplate("templateRows");

        WidgetExtension::updateProperties();
    }

    void LuaGrid::updateChildren()
    {
        WidgetExtension::updateChildren();
    }

    const std::vector<std::string_view>& LuaGrid::allUsedProperties() const
    {
        static std::vector<std::string_view> usedProps = std::invoke([this] {
            std::vector<std::string_view> props = { "gap", "rowGap", "columnGap", "templateColumns", "templateRows" };
            auto baseProps = WidgetExtension::allUsedProperties();
            props.insert(props.end(), baseProps.begin(), baseProps.end());
            return props;
        });
        return usedProps;
    }
}
