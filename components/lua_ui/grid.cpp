#include "grid.hpp"

#include <algorithm>
#include <cmath>
#include <string>

namespace LuaUi
{
    namespace
    {
        int alignSize(int container, int content, Alignment alignment)
        {
            switch (alignment)
            {
                case Alignment::Start:
                    return 0;
                case Alignment::Center:
                    return (container - content) / 2;
                case Alignment::End:
                    return container - content;
            }
            return 0;
        }

        // Parses an external row/column line value as an integer index or nil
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

        // Parses an external row/column span value as an integer span or nil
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

        // Returns true if the requested grid cell rectangle is currently unoccupied
        bool isAreaFree(
            const std::vector<std::vector<bool>>& occupied, int column, int row, int columnSpan, int rowSpan)
        {
            for (int r = row; r < row + rowSpan; ++r)
            {
                for (int c = column; c < column + columnSpan; ++c)
                {
                    if (r < static_cast<int>(occupied.size()) && c < static_cast<int>(occupied[r].size())
                        && occupied[r][c])
                        return false;
                }
            }
            return true;
        }

        // Grows the occupancy matrix so it can represent at least the requested row/column count
        void ensureOccupiedSize(std::vector<std::vector<bool>>& occupied, int rows, int columns)
        {
            if (rows <= 0 || columns <= 0)
                return;

            if (occupied.size() < static_cast<size_t>(rows))
                occupied.resize(rows);
            for (auto& row : occupied)
            {
                if (row.size() < static_cast<size_t>(columns))
                    row.resize(columns, false);
            }
        }

        // Marks all cells in the requested grid cell rectangle as occupied.
        void reserveArea(std::vector<std::vector<bool>>& occupied, int column, int row, int columnSpan, int rowSpan)
        {
            ensureOccupiedSize(occupied, row + rowSpan, column + columnSpan);
            for (int r = row; r < row + rowSpan; ++r)
            {
                for (int c = column; c < column + columnSpan; ++c)
                    occupied[r][c] = true;
            }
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
        if (!value.is<sol::table>())
            throw std::logic_error(std::string("Property \"") + std::string(propertyName)
                + "\" track at index " + std::to_string(index) + " must be a table with { size, relativeSize }");

        const sol::table table = value.as<sol::table>();

        const sol::object sizeValue = table.get<sol::object>("size");
        const sol::object relativeSizeValue = table.get<sol::object>("relativeSize");

        if (!(sizeValue == sol::nil || sizeValue.is<int>() || sizeValue.is<double>()))
            throw std::logic_error(std::string("Property \"") + std::string(propertyName)
                + "\" track at index " + std::to_string(index) + " has invalid \"size\" value");
        if (!(relativeSizeValue == sol::nil || relativeSizeValue.is<float>() || relativeSizeValue.is<double>()
                || relativeSizeValue.is<int>()))
            throw std::logic_error(std::string("Property \"") + std::string(propertyName)
                + "\" track at index " + std::to_string(index) + " has invalid \"relativeSize\" value");

        GridTrackDefinition def;
        def.mSize = sizeValue == sol::nil ? 0 : static_cast<int>(std::round(sizeValue.as<double>()));
        def.mRelativeSize = relativeSizeValue == sol::nil ? 0.f : static_cast<float>(relativeSizeValue.as<double>());
        return def;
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

        if (columnValue != sol::nil && column < 1)
            throw std::logic_error(std::string("External value \"column\" for grid child at index ")
                + std::to_string(index + 1) + " must be >= 1 when provided");
        if (rowValue != sol::nil && row < 1)
            throw std::logic_error(std::string("External value \"row\" for grid child at index ")
                + std::to_string(index + 1) + " must be >= 1 when provided");
        if (columnSpan < 0)
            throw std::logic_error(std::string("External value \"columnSpan\" for grid child at index ")
                + std::to_string(index + 1) + " must be >= 0 when provided");
        if (rowSpan < 0)
            throw std::logic_error(std::string("External value \"rowSpan\" for grid child at index ")
                + std::to_string(index + 1) + " must be >= 0 when provided");

        placement.mHasExplicitColumn = columnValue != sol::nil;
        placement.mHasExplicitRow = rowValue != sol::nil;
        placement.mResolvedColumn = placement.mHasExplicitColumn ? (column - 1) : 0;
        placement.mResolvedRow = placement.mHasExplicitRow ? (row - 1) : 0;
        placement.mColumnSpan = columnSpan + 1;
        placement.mRowSpan = rowSpan + 1;

        return placement;
    }

    void LuaGrid::updateProperties()
    {
        mGap = propertyValue("gap", 0);
        mRowGap = propertyValue("rowGap", 0);
        mColumnGap = propertyValue("columnGap", 0);
        mHorizontalAlign = propertyValue("horizontalAlign", Alignment::Start);
        mVerticalAlign = propertyValue("verticalAlign", Alignment::Start);
        mTemplateColumns = parseTrackTemplate("templateColumns");
        mTemplateRows = parseTrackTemplate("templateRows");

        WidgetExtension::updateProperties();
    }

    void LuaGrid::updateChildren()
    {
        const auto& gridChildren = children();
        std::vector<GridChildPlacement> placements;
        placements.reserve(gridChildren.size());

        int requiredColumns = static_cast<int>(mTemplateColumns.size());
        int requiredRows = static_cast<int>(mTemplateRows.size());

        std::vector<std::vector<bool>> occupied;

        for (size_t i = 0; i < gridChildren.size(); ++i)
            placements.push_back(readChildPlacement(gridChildren[i], i));

        for (auto& placement : placements)
        {
            if (placement.mHasExplicitColumn && placement.mHasExplicitRow)
            {
                if (!isAreaFree(occupied, placement.mResolvedColumn, placement.mResolvedRow, placement.mColumnSpan,
                    placement.mRowSpan))
                {
                    throw std::logic_error("Grid child explicit placement overlaps another child");
                }

                reserveArea(occupied, placement.mResolvedColumn, placement.mResolvedRow, placement.mColumnSpan, 
                    placement.mRowSpan);
                requiredColumns = std::max(requiredColumns, placement.mResolvedColumn + placement.mColumnSpan);
                requiredRows = std::max(requiredRows, placement.mResolvedRow + placement.mRowSpan);
            }
        }

        for (auto& placement : placements)
        {
            if (placement.mHasExplicitColumn && !placement.mHasExplicitRow)
            {
                int row = 0;
                while (!isAreaFree(occupied, placement.mResolvedColumn, row, placement.mColumnSpan, placement.mRowSpan))
                    ++row;

                placement.mResolvedRow = row;
                reserveArea(occupied, placement.mResolvedColumn, placement.mResolvedRow, placement.mColumnSpan,
                    placement.mRowSpan);
                requiredColumns = std::max(requiredColumns, placement.mResolvedColumn + placement.mColumnSpan);
                requiredRows = std::max(requiredRows, placement.mResolvedRow + placement.mRowSpan);
            }
            else if (!placement.mHasExplicitColumn && placement.mHasExplicitRow)
            {
                int column = 0;
                while (!isAreaFree(occupied, column, placement.mResolvedRow, placement.mColumnSpan, placement.mRowSpan))
                    ++column;

                placement.mResolvedColumn = column;
                reserveArea(occupied, placement.mResolvedColumn, placement.mResolvedRow, placement.mColumnSpan,
                    placement.mRowSpan);
                requiredColumns = std::max(requiredColumns, placement.mResolvedColumn + placement.mColumnSpan);
                requiredRows = std::max(requiredRows, placement.mResolvedRow + placement.mRowSpan);
            }
        }

        int autoColumn = 0;
        int autoRow = 0;
        const int autoFlowColumns = static_cast<int>(mTemplateColumns.size());

        for (auto& placement : placements)
        {
            if (placement.mHasExplicitColumn || placement.mHasExplicitRow)
                continue;

            const bool enforceTemplateColumnWrap = autoFlowColumns > 0 && placement.mColumnSpan <= autoFlowColumns;

            while (true)
            {
                if (enforceTemplateColumnWrap && autoColumn + placement.mColumnSpan > autoFlowColumns)
                {
                    autoColumn = 0;
                    autoRow += 1;
                    continue;
                }

                if (isAreaFree(occupied, autoColumn, autoRow, placement.mColumnSpan, placement.mRowSpan))
                {
                    placement.mResolvedColumn = autoColumn;
                    placement.mResolvedRow = autoRow;
                    reserveArea(occupied, placement.mResolvedColumn, placement.mResolvedRow, placement.mColumnSpan,
                        placement.mRowSpan);
                    requiredColumns = std::max(requiredColumns, placement.mResolvedColumn + placement.mColumnSpan);
                    requiredRows = std::max(requiredRows, placement.mResolvedRow + placement.mRowSpan);

                    autoColumn += placement.mColumnSpan;
                    break;
                }

                autoColumn += 1;
                if ((enforceTemplateColumnWrap && autoColumn >= autoFlowColumns)
                    || (!enforceTemplateColumnWrap && autoColumn >= std::max(1, requiredColumns)))
                {
                    autoColumn = 0;
                    autoRow += 1;
                }
            }
        }

        if (requiredColumns <= 0)
            requiredColumns = 1;
        if (requiredRows <= 0)
            requiredRows = 1;

        const MyGUI::IntSize gridSize = getContentSize();
        const int columnGap = mColumnGap != 0 ? mColumnGap : mGap;
        const int rowGap = mRowGap != 0 ? mRowGap : mGap;

        const int totalColumnGap = std::max(0, requiredColumns - 1) * columnGap;
        const int totalRowGap = std::max(0, requiredRows - 1) * rowGap;
        const int usableWidth = std::max(0, gridSize.width - totalColumnGap);
        const int usableHeight = std::max(0, gridSize.height - totalRowGap);

        const auto resolveTrackPixels = [](const auto& templateTracks, int requiredCount, int availablePixels) {
            std::vector<int> trackPixels(requiredCount, 0);
            int fixedPixels = 0;
            float relativeTotal = 0.f;

            for (int i = 0; i < requiredCount; ++i)
            {
                if (i < static_cast<int>(templateTracks.size()))
                {
                    const auto& track = templateTracks[i];
                    const float relativeSize = std::max(0.f, track.mRelativeSize);
                    if (relativeSize > 0.f)
                        relativeTotal += relativeSize;
                    else
                        fixedPixels += track.mSize;
                }
                else
                {
                    // Implicit tracks default to relativeSize=1 for now.
                    relativeTotal += 1.f;
                }
            }

            const int relativePixels = std::max(0, availablePixels - fixedPixels);
            for (int i = 0; i < requiredCount; ++i)
            {
                float relativeSize = 1.f;
                int size = 0;
                if (i < static_cast<int>(templateTracks.size()))
                {
                    const auto& track = templateTracks[i];
                    relativeSize = std::max(0.f, track.mRelativeSize);
                    size = track.mSize;
                }

                int relativeResolved = 0;
                if (relativeTotal > 0.f && relativeSize > 0.f)
                    relativeResolved = static_cast<int>(std::round((relativePixels * relativeSize) / relativeTotal));

                trackPixels[i] = std::max(0, size + relativeResolved);
            }

            return trackPixels;
        };

        const std::vector<int> columnTrackPixels = resolveTrackPixels(mTemplateColumns, requiredColumns, usableWidth);
        const std::vector<int> rowTrackPixels = resolveTrackPixels(mTemplateRows, requiredRows, usableHeight);

        std::vector<int> columnPrefix(requiredColumns + 1, 0);
        std::vector<int> rowPrefix(requiredRows + 1, 0);

        for (int c = 0; c < requiredColumns; ++c)
            columnPrefix[c + 1] = columnPrefix[c] + columnTrackPixels[c];
        for (int r = 0; r < requiredRows; ++r)
            rowPrefix[r + 1] = rowPrefix[r] + rowTrackPixels[r];

        const int resolvedTracksWidth = columnPrefix[requiredColumns] + std::max(0, requiredColumns - 1) * columnGap;
        const int resolvedTracksHeight = rowPrefix[requiredRows] + std::max(0, requiredRows - 1) * rowGap;
        const int horizontalShift = alignSize(gridSize.width, resolvedTracksWidth, mHorizontalAlign);
        const int verticalShift = alignSize(gridSize.height, resolvedTracksHeight, mVerticalAlign);

        for (auto& placement : placements)
        {
            const int startColumn = std::clamp(placement.mResolvedColumn, 0, requiredColumns - 1);
            const int startRow = std::clamp(placement.mResolvedRow, 0, requiredRows - 1);
            const int endColumn = std::clamp(placement.mResolvedColumn + placement.mColumnSpan, startColumn + 1, requiredColumns);
            const int endRow = std::clamp(placement.mResolvedRow + placement.mRowSpan, startRow + 1, requiredRows);

            const int x = horizontalShift + columnPrefix[startColumn] + startColumn * columnGap;
            const int y = verticalShift + rowPrefix[startRow] + startRow * rowGap;
            const int width = std::max(0, (columnPrefix[endColumn] - columnPrefix[startColumn])
                + std::max(0, endColumn - startColumn - 1) * columnGap);
            const int height = std::max(0, (rowPrefix[endRow] - rowPrefix[startRow])
                + std::max(0, endRow - startRow - 1) * rowGap);

            placement.mWidget->clearForced();
            placement.mWidget->forcePosition(MyGUI::IntPoint(x, y));
            placement.mWidget->forceSize(MyGUI::IntSize(width, height));
            placement.mWidget->updateCoord();
        }

        WidgetExtension::updateChildren();
    }

    void LuaGrid::updateCoord()
    {
        updateChildren();
        WidgetExtension::updateCoord();
    }

    const std::vector<std::string_view>& LuaGrid::allUsedProperties() const
    {
        static std::vector<std::string_view> usedProps = std::invoke([this] {
            std::vector<std::string_view> props = {
                "gap",
                "rowGap",
                "columnGap",
                "horizontalAlign",
                "verticalAlign",
                "templateColumns",
                "templateRows",
            };
            auto baseProps = WidgetExtension::allUsedProperties();
            props.insert(props.end(), baseProps.begin(), baseProps.end());
            return props;
        });
        return usedProps;
    }
}
