import Toybox.Lang;
import Toybox.Test;

// Calendar complication gives time only; title is a manual setting.
// Format must fit the long line without clipping the time.

(:test)
function testCalendarEventTitleFits(logger as Test.Logger) as Boolean {
    return DataHelper.formatCalendarEventTitle("16:00", "Dentist", 15).equals("16:00 DENTIST");
}

(:test)
function testCalendarEventTitleTruncates(logger as Test.Logger) as Boolean {
    var line = DataHelper.formatCalendarEventTitle("16:00", "Lucia pediatrician appointment", 15);
    return line.equals("16:00 LUCIA PED") && line.length() == 15;
}

(:test)
function testCalendarEventTitleEmpty(logger as Test.Logger) as Boolean {
    return DataHelper.formatCalendarEventTitle("16:00", "  ", 15).equals("16:00");
}

// Smart context line: event title only inside the 24h window, else
// tomorrow weather fallback. Args: eventLine, eventStart, now, fallback.

(:test)
function testSmartContextEventWithin24h(logger as Test.Logger) as Boolean {
    var now = 1000000;
    var line = DataHelper.formatSmartContextLine(
        "16:00 DENTIST", now + 23 * 3600, now, "TMRW 62/48 20%");
    return line.equals("16:00 DENTIST");
}

(:test)
function testSmartContextEventOutside24hTomorrowWeather(logger as Test.Logger) as Boolean {
    var now = 1000000;
    var line = DataHelper.formatSmartContextLine(
        "16:00 DENTIST", now + 25 * 3600, now, "TMRW 62/48 20%");
    return line.equals("TMRW 62/48 20%");
}

(:test)
function testSmartContextNoEventTomorrowWeather(logger as Test.Logger) as Boolean {
    var now = 1000000;
    return DataHelper.formatSmartContextLine("", 0, now, "TMRW 58/47 RAIN9A")
        .equals("TMRW 58/47 RAIN9A");
}

(:test)
function testParseNextEventStart(logger as Test.Logger) as Boolean {
    // 2027-01-01 16:00 at UTC-8 is 2027-01-02 00:00 UTC.
    var parsed = DataHelper.parseNextEventStart("2027-01-01 16:00", -8 * 3600);
    return parsed == 1798848000
        && DataHelper.parseNextEventStart("", -8 * 3600) == 0
        && DataHelper.parseNextEventStart("2027-13-01 16:00", -8 * 3600) == 0;
}

(:test)
function testEventTitleTimeFirstCap15(logger as Test.Logger) as Boolean {
    var long = DataHelper.formatCalendarEventTitle("16:00", "A very long calendar event title here", 15);
    var exact = DataHelper.formatCalendarEventTitle("09:30", "Dentist apt", 15);
    return long.length() == 15 && long.substring(0, 5).equals("16:00")
        && exact.equals("09:30 DENTIST A");
}
