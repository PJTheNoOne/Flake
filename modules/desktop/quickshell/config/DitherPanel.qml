// A solid panel whose edges fade out as a pixel-art dither: `color` drawn
// as an ordered (4×4 Bayer) dither over the outer `fadeCols` cell columns
// (left and right) and `fadeRows` cell rows (top and bottom), one coverage
// step per cell, so the fade stays on the 9×16 grid. With 3 cells the steps
// are 75%, 50%, 25% of the pixels, like CP437's ▓ ▒ ░ but with no gap
// column. In the corners the thinner of the two fades wins.
//
// Each band of cells with one coverage is filled with a repeating 4×4
// pattern (the Bayer tile cut at that coverage), anchored to the canvas
// origin, so a paint is a few dozen fills, not one per pixel.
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

    // [start, end, coverage] spans along one axis `total` px long: the fade
    // cells from each edge inwards, and the solid middle.
    function spans(total, cell, steps) {
        const fade = Math.min(steps * cell, Math.floor(total / 2));
        const out = [];
        for (let i = 0; i * cell < fade; i++)
            out.push([i * cell, Math.min((i + 1) * cell, fade), coverage(i, steps)]);
        if (total - 2 * fade > 0)
            out.push([fade, total - fade, 1]);
        for (let i = Math.ceil(fade / cell) - 1; i >= 0; i--)
            out.push([total - Math.min((i + 1) * cell, fade), total - i * cell, coverage(i, steps)]);
        return out;
    }

    onPaint: {
        const ctx = getContext("2d");
        const w = Math.floor(width), h = Math.floor(height);
        ctx.clearRect(0, 0, width, height);
        if (w <= 0 || h <= 0)
            return;

        // One fill style per coverage: the plain colour for solid, else a
        // 4×4 tile with the pixels whose threshold is below the coverage.
        const styles = {};
        const styleFor = cov => {
            if (cov >= 1)
                return panel.color;
            if (!styles[cov]) {
                const tile = ctx.createImageData(4, 4);
                const rgba = [panel.color.r, panel.color.g, panel.color.b, panel.color.a].map(v => Math.round(v * 255));
                for (let y = 0; y < 4; y++) {
                    for (let x = 0; x < 4; x++) {
                        if (bayer[y][x] < cov * 16)
                            for (let c = 0; c < 4; c++)
                                tile.data[(y * 4 + x) * 4 + c] = rgba[c];
                    }
                }
                styles[cov] = ctx.createPattern(tile, "repeat");
            }
            return styles[cov];
        };

        const columns = spans(w, Theme.cellW, fadeCols);
        for (const [y0, y1, rowCov] of spans(h, Theme.cellH, fadeRows)) {
            for (const [x0, x1, colCov] of columns) {
                ctx.fillStyle = styleFor(Math.min(rowCov, colCov));
                ctx.fillRect(x0, y0, x1 - x0, y1 - y0);
            }
        }
    }
}
