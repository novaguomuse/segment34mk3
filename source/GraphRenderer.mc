// Personal beta memory trim v1.0.18: graph rendering removed.
// Stub keeps field-code checks compiling; graph codes render nothing.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class GraphRenderer {
    var tempUnit as String = "C";
    var cachedGraphData2 as Array<Number>? = null;
    static function isGraphCode(code as Number) as Boolean { return false; }
    static function graphCodeToDataSource(code as Number) as Number { return 0; }
    function initialize() {}
    function clearCache() as Void {}
    function configure(barWidth as Number, barSpacing as Number,
        targetWidth as Number, halfWidth as Number, halfMarginY as Number,
        fontLabel as WatchUi.FontResource?, labelHeight as Number,
        propGraphData as Number, propGraphStyle as Number,
        propGraphXAxisLabels as Boolean, propGraphYAxisLabels as Boolean,
        xLabelYOffset as Number, propIs24H as Boolean,
        propIsMetricDistance as Boolean, propPressureUnit as Number) as Void {}
    function getCachedDataArray(dataSource as Number, currentMinute as Number) as Array<Number>? { return null; }
    function drawGraph(dc as Graphics.Dc, data as Array<Number>?,
        data2 as Array<Number>?, centerX as Number, y as Number,
        height as Number, colors as Array<Graphics.ColorType>) as Void {}
}
