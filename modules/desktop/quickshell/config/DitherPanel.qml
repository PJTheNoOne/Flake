// A solid panel whose edges fade out as a pixel-art dither: `color` drawn
// as an ordered (4×4 Bayer) dither over the outer `fadeCols` cell columns
// (left and right) and `fadeRows` cell rows (top and bottom), one coverage
// step per cell, so the fade stays on the 9×16 grid. With 3 cells the steps
// are 75%, 50%, 25% of the pixels, like CP437's ▓ ▒ ░ but with no gap
// column. In the corners the thinner of the two fades wins.
import QtQuick

Canvas {
    id: panel

    property color color: "black"
    property int fadeCols: 3
    property int fadeRows: 3

    // Bayer 4×4 thresholds, 0..15
    readonly property var bayer: [
        [0, 8, 2, 10],
        [12, 4, 14, 6],
        [3, 11, 1, 9],
        [15, 7, 13, 5]
    ]

    smooth: false // keep the dither's pixels sharp when scaled
    // A Canvas ignores paint requests until its window is on screen (the
    // launcher's starts hidden), so paint again once it can.
    onAvailableChanged: requestPaint()
    onVisibleChanged: requestPaint()
    onColorChanged: requestPaint()
    onFadeColsChanged: requestPaint()
    onFadeRowsChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    // Coverage (0..1) of the cell `index` cells in from an edge, for a fade
    // `steps` cells deep: 3 steps give 1/4, 2/4, 3/4, then 1 inside.
    function coverage(index, steps) {
        return index >= steps ? 1 : (index + 1) / (steps + 1);
    }

    onPaint: {
        const ctx = getContext("2d");
        const w = Math.floor(width), h = Math.floor(height);
        ctx.clearRect(0, 0, width, height);
        if (w <= 0 || h <= 0)
            return;

        const fadeW = Math.min(fadeCols * Theme.cellW, Math.floor(w / 2));
        const fadeH = Math.min(fadeRows * Theme.cellH, Math.floor(h / 2));

        // Coverage per column, from the nearer left or right edge
        const columnCoverage = [];
        for (let x = 0; x < w; x++)
            columnCoverage.push(coverage(Math.floor(Math.min(x, w - 1 - x) / Theme.cellW), fadeCols));

        ctx.fillStyle = color;
        ctx.beginPath();

        // The solid middle, as one rectangle
        ctx.rect(fadeW, fadeH, w - 2 * fadeW, h - 2 * fadeH);

        // Every lit fade pixel goes into the same path, filled once.
        for (let y = 0; y < h; y++) {
            const rowCoverage = coverage(Math.floor(Math.min(y, h - 1 - y) / Theme.cellH), fadeRows);
            const pattern = bayer[y % 4];
            const inMiddleRows = y >= fadeH && y < h - fadeH;

            for (let x = 0; x < w; x++) {
                // Middle rows: only the left and right fades, not the solid part
                if (inMiddleRows && x === fadeW)
                    x = w - fadeW;
                if (x >= w)
                    break;
                const threshold = Math.min(rowCoverage, columnCoverage[x]) * 16;
                if (pattern[x % 4] < threshold)
                    ctx.rect(x, y, 1, 1);
            }
        }
        ctx.fill();
    }
}
