using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.System;
using Toybox.Activity;
using Toybox.ActivityMonitor;
using Toybox.SensorHistory;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.Math;
using Toybox.Lang;
using Toybox.UserProfile;
using Toybox.Weather;

// Airbus-style PFD watch face.
// All layout coordinates are in a 1024x1024 "mockup" space and scaled to the
// real screen (416x416 on Epix Gen 2) by sx()/sy().
class AirbusPFDView extends WatchUi.WatchFace {

    const C_SKY = 0x1E78FF;
    const C_GROUND = 0x8B4A1C;
    const C_TAPE = 0x555555;
    const C_GREEN = 0x00FF00;
    const C_YELLOW = 0xFFFF00;
    const C_MAGENTA = 0xFF00FF;
    const C_BLUE = 0x33AAFF;
    const C_PURPLE = 0xB040FF;
    const C_RED = 0xFF0000;
    const C_AMBER = 0xFF8C00;
    const C_RING = 0x6A6A6A;
    // Set true to log any element that comes within 7 px of the round edge.
    const DEBUG_BOUNDS = false;
    const TIME_ZOOM = false;
    const MEASURE_GLYPHS = false;
    // Drop the attitude sphere (and the bank marks / time that sit on it) so the
    // header status row has a few pixels of clearance from the yellow index triangle.
    const ATT_DY = 30;
    // Title style: 0 = polygon lettering, 1 = plain "AIRBUS" in the largest bold system font that fits.
    const TITLE_STYLE = 2; // 0 = drawn letters, 1 = system font, 2 = title.png image

    var mAwake = true;
    var mW = 416;
    var mH = 416;
    var mTimeFont = Graphics.FONT_NUMBER_MILD;
    var mTimeVector = false;
    var mTimeY = 0;
    var mTimeSize = 0;
    var mTimeFace = "number";
    var mTimeCellW = 0;
    var mColonAdv = 0;
    var mColonInkL = 0;
    var mColonInkR = 0;
    var mDigitInkL = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    var mDigitInkR = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    var mTimeOverrideHour = -1;
    var mTimeOverrideMin = -1;
    var mHeartBmp = null;
    // Label font: the system XTINY, unless this device's XTINY is taller than
    // epix2's (31 px) scaled to this screen; then a Roboto Condensed Bold vector
    // font of the scaled height (fenix 8 / API 6 system fonts are larger).
    var mSmallFont = Graphics.FONT_XTINY;
    var mMtnBmp = null;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc) {
        mW = dc.getWidth();
        mH = dc.getHeight();
        chooseSmallFont(dc);
        chooseTimeFont(dc);
        measureTimeGlyphs(dc);
        loadIconBitmaps();
    }

    (:legacy) function chooseSmallFont(dc) {
        mSmallFont = Graphics.FONT_XTINY;
        var limit = (31 * mH / 416.0 + 0.999).toNumber();
        var h = dc.getFontHeight(Graphics.FONT_XTINY);
        if (h <= limit + 1 || !(Graphics has :getVectorFont)) {
            return;
        }
        var wlimit = (48 * mW / 416.0 + 0.999).toNumber();
        var size = limit;
        while (size >= 16) {
            var vf = Graphics.getVectorFont({:face => ["RobotoCondensedBold", "BionicBold", "Swiss721Bold"], :size => size});
            if (vf != null && dc.getFontHeight(vf) <= limit && dc.getTextWidthInPixels("4400", vf) <= wlimit) {
                mSmallFont = vf;
                if (DEBUG_BOUNDS) {
                    System.println("SMALLFONT xtinyH=" + h + " limit=" + limit + " vector size=" + size + " h=" + dc.getFontHeight(vf));
                }
                return;
            }
            size -= 1;
        }
    }

    function loadIconBitmaps() {
        if (mHeartBmp == null) {
            mHeartBmp = WatchUi.loadResource(Rez.Drawables.HeartIcon);
        }
        if (mMtnBmp == null) {
            mMtnBmp = WatchUi.loadResource(Rez.Drawables.MountainIcon);
        }
    }

    // Draw a bitmap centred at device pixel (cx, cy).
    function drawIconAt(dc, bmp, cx, cy, name) {
        if (bmp == null) {
            return;
        }
        var w = bmp.getWidth();
        var h = bmp.getHeight();
        var x = (cx - w / 2).toNumber();
        var y = (cy - h / 2).toNumber();
        dc.drawBitmap(x, y, bmp);
        chkBox(name, x, y, x + w, y + h);
        if (DEBUG_BOUNDS) {
            System.println("ICON " + name + " " + x + "," + y + " " + w + "x" + h);
        }
    }

    function timePitch10Y() {
        return sy(425 + ATT_DY);
    }

    // Just below the yellow roll pointer that sits at the top of the sphere.
    function timeSlotTop() {
        return sy(258 + ATT_DY) + 3;
    }

    // A few px above the 10-degree pitch bar and the "10" labels on it.
    function timeSlotBottom(dc) {
        return timePitch10Y() - 7;
    }

    // Prefer tight glyph height when the font reports extra leading.
    (:legacy) function timeVisualHeight(dc, font, isVector) {
        var h = dc.getFontHeight(font);
        if (dc has :getTextDimensions) {
            var dim = dc.getTextDimensions("08:08", font);
            if (dim != null && dim.size() > 1 && dim[1] > 0 && dim[1] < h) {
                h = dim[1];
            }
        }
        if (isVector) {
            return h;
        }
        var v = (h * 0.52).toNumber();
        if (v < 16) {
            v = h;
        }
        return v;
    }

    // Widest 24h HH:MM from a short list of wide digit pairs (avoids a 84-call watchdog).
    function timeDigitCellW(dc, font) {
        var maxW = 0;
        var i = 0;
        while (i <= 9) {
            var pw = dc.getTextWidthInPixels("" + i, font);
            if (pw > maxW) {
                maxW = pw;
            }
            i += 1;
        }
        return maxW;
    }

    function timeMaxWidth(dc, font) {
        return 4 * timeDigitCellW(dc, font) + dc.getTextWidthInPixels(":", font);
    }

    // Measure advances at runtime. If they match Swiss721Bold @ 56 (cell 31,
    // colon 17), use ink bounds from a 55 px raster of swiss_721_bd.ttf
    // (CIQ size 56 has font height 56). Otherwise centre each advance box.
    function measureTimeGlyphs(dc) {
        var font = mTimeFont;
        var i = 0;
        mTimeCellW = 0;
        while (i <= 9) {
            var w = dc.getTextWidthInPixels("" + i, font);
            mDigitInkL[i] = 0;
            mDigitInkR[i] = w;
            if (w > mTimeCellW) {
                mTimeCellW = w;
            }
            i += 1;
        }
        mColonAdv = dc.getTextWidthInPixels(":", font);
        mColonInkL = 0;
        mColonInkR = mColonAdv;

        if ((mTimeFace.equals("Swiss721Bold")) && (mTimeCellW == 31) && (mColonAdv == 17)) {
            // Exclusive ink [L, R) relative to a left-justified origin,
            // measured from the epix2 simulator's raster of Swiss721Bold @ 56.
            mDigitInkL = [2, 5, 1, 2, 1, 2, 2, 2, 2, 2];
            mDigitInkR = [30, 22, 29, 30, 29, 30, 30, 29, 30, 30];
            mColonInkL = 4;
            mColonInkR = 12;
        } else if (mTimeFace.equals("Swiss721Bold") && mTimeCellW > 0) {
            // Other screen sizes: scale the measured size-56 ink proportionally.
            var k = mTimeCellW / 31.0;
            var L0 = [2, 5, 1, 2, 1, 2, 2, 2, 2, 2];
            var R0 = [30, 22, 29, 30, 29, 30, 30, 29, 30, 30];
            var j = 0;
            while (j <= 9) {
                mDigitInkL[j] = (L0[j] * k + 0.5).toNumber();
                mDigitInkR[j] = (R0[j] * k + 0.5).toNumber();
                j += 1;
            }
            mColonInkL = (4 * mColonAdv / 17.0 + 0.5).toNumber();
            mColonInkR = (12 * mColonAdv / 17.0 + 0.5).toNumber();
        }
        if (DEBUG_BOUNDS) {
            System.println("TIME glyphs face=" + mTimeFace + " size=" + mTimeSize + " cellW=" + mTimeCellW + " colonAdv=" + mColonAdv + " colonInk=[" + mColonInkL + "," + mColonInkR + ")");
        }
    }

    function hourMinNow() {
        if (mTimeOverrideHour >= 0) {
            return [mTimeOverrideHour, mTimeOverrideMin];
        }
        var ct = System.getClockTime();
        return [ct.hour, ct.min];
    }

    function digitPenX(cellX, d) {
        return cellX + mTimeCellW / 2.0 - (mDigitInkL[d] + mDigitInkR[d]) / 2.0;
    }

    function colonPenX(cx) {
        return cx - (mColonInkL + mColonInkR) / 2.0;
    }

    // CIQ drawText floors a Float x, which would pull every .5 pen left and
    // leave 1s (and 7s) a half-pixel off-centre, un-balancing the colon gaps.
    // Snap to the nearest integer, with halves rounded away from the colon so
    // left and right cells stay symmetric about x.
    function snapPenX(pen, cx) {
        var fl = pen.toNumber();
        var frac = pen - fl;
        if (frac < 0.499) {
            return fl;
        }
        if (frac > 0.501) {
            return fl + 1;
        }
        if (pen < cx) {
            return fl;
        }
        return fl + 1;
    }

    // Sit the time as low as allowed (just above the 10 labels) for this font.
    (:legacy) function timeYForFont(dc, font, isVector) {
        var h = timeVisualHeight(dc, font, isVector);
        return (timeSlotBottom(dc) - h / 2.0).toNumber();
    }

    // Drop the already-chosen font a few px (same size). Outline stays >= 2 px
    // above the 10-degree bar so the labels still have 1-2 px of clearance.
    function timeNudgeDown(dc) {
        if (mTimeY <= 0) {
            return;
        }
        var h = timeVisualHeight(dc, mTimeFont, mTimeVector);
        var outlineBot = mTimeY + h / 2.0 + 2;
        var room = (timePitch10Y() - 2 - outlineBot).toNumber();
        var nudge = 3;
        if (nudge > room) {
            nudge = room;
        }
        if (nudge < 1) {
            return;
        }
        // Do not use timeFitsAt here: that still enforces the pre-nudge slot
        // bottom. Moving down only improves sphere-side clearance.
        var y = mTimeY + nudge;
        var top = y - h / 2.0;
        var bot = y + h / 2.0;
        var acy = sy(500 + ATT_DY);
        var ar = sx(265) - 1;
        var half = timeMaxWidth(dc, mTimeFont) / 2.0 + 1;
        if (timePointInSphere(acy, ar, half * 0.65, top)
                && timePointInSphere(acy, ar, half, top + 0.25 * h)
                && timePointInSphere(acy, ar, half, y)
                && timePointInSphere(acy, ar, half, bot)) {
            mTimeY = y;
        }
    }

    function timePointInSphere(acy, ar, dx, y) {
        var dy = y - acy;
        return (dx * dx + dy * dy) <= (ar * ar);
    }

    // Bottom above the 10 labels, top just below the roll pointer, sides
    // within 1-2 px of the sphere. Digit caps are rounded, so the AABB
    // corners are not tested against the circle.
    function timeFitsAt(dc, font, y, isVector) {
        var w = timeMaxWidth(dc, font);
        var h = timeVisualHeight(dc, font, isVector);
        var top = y - h / 2.0;
        var bot = y + h / 2.0;
        if (bot > timeSlotBottom(dc)) {
            return false;
        }
        if (top < timeSlotTop()) {
            return false;
        }
        var acy = sy(500 + ATT_DY);
        var ar = sx(265) - 1;
        var half = w / 2.0 + 1;
        if (!timePointInSphere(acy, ar, half * 0.65, top)) {
            return false;
        }
        // Sides of a "0"/"8" reach full width around a quarter of the way down the cap.
        if (!timePointInSphere(acy, ar, half, top + 0.25 * h)) {
            return false;
        }
        if (!timePointInSphere(acy, ar, half, y)) {
            return false;
        }
        if (!timePointInSphere(acy, ar, half, bot)) {
            return false;
        }
        return true;
    }

    // How well a font fills the marked ~130x60 slot (width x height, capped).
    function timeFillScore(dc, font, isVector) {
        var tw = 130;
        var th = 60;
        var w = timeMaxWidth(dc, font);
        var h = timeVisualHeight(dc, font, isVector);
        if (w > tw) {
            w = tw;
        }
        if (h > th) {
            h = th;
        }
        return w * h;
    }

    function timeCenterY(dc) {
        if (mTimeY > 0) {
            return mTimeY;
        }
        return timeYForFont(dc, mTimeFont, mTimeVector);
    }

    function acceptTimeFont(dc, font, isVector, face, size) {
        var y = timeYForFont(dc, font, isVector);
        var ok = timeFitsAt(dc, font, y, isVector);
        if (DEBUG_BOUNDS) {
            System.println("TIME try " + face + " size=" + size + " h=" + timeVisualHeight(dc, font, isVector) + " w=" + timeMaxWidth(dc, font) + " y=" + y + " top=" + (y - timeVisualHeight(dc, font, isVector) / 2.0) + " ok=" + ok);
        }
        if (ok) {
            mTimeFont = font;
            mTimeVector = isVector;
            mTimeY = y;
            mTimeSize = size;
            mTimeFace = face;
            return true;
        }
        return false;
    }

    // Largest font that fills the slot just below the sky-pointer and just
    // above the 10 labels, with sides close to the sphere edge.
    function chooseTimeFont(dc) {
        mTimeVector = false;
        mTimeFont = Graphics.FONT_NUMBER_MILD;
        mTimeY = 0;
        mTimeSize = 0;
        mTimeFace = "number-mild";

        if (Graphics has :getVectorFont) {
            // Wider faces first so a size that fills the ~130 px slot is preferred
            // over a narrower equal-height face.
            var faces = ["Swiss721Bold", "RobotoCondensedBold", "BionicBold", "Swiss721Regular", "RobotoCondensedRegular", "TomorrowBold", "ExoSemiBold", "RobotoBold"];
            var fi = 0;
            while (fi < faces.size()) {
                var size = 80;
                var bestForFace = 0;
                var bestFont = null;
                while (size >= 40) {
                    var vf = Graphics.getVectorFont({:face => faces[fi], :size => size});
                    if (vf != null && timeFitsAt(dc, vf, timeYForFont(dc, vf, true), true)) {
                        bestForFace = size;
                        bestFont = vf;
                        break;
                    }
                    size -= 1;
                }
                if (bestFont != null) {
                    var take = false;
                    if (mTimeSize == 0) {
                        take = true;
                    } else {
                        var score = timeFillScore(dc, bestFont, true);
                        var cur = timeFillScore(dc, mTimeFont, true);
                        if (score > cur) {
                            take = true;
                        } else if ((score == cur) && (mTimeSize < bestForFace)) {
                            take = true;
                        }
                    }
                    if (take) {
                        acceptTimeFont(dc, bestFont, true, faces[fi], bestForFace);
                        // First (boldest) face that fits wins; don't trade the
                        // heavy face for a regular one that is 1 px taller.
                        break;
                    } else if (DEBUG_BOUNDS) {
                        System.println("TIME skip " + faces[fi] + " size=" + bestForFace + " w=" + timeMaxWidth(dc, bestFont) + " h=" + timeVisualHeight(dc, bestFont, true) + " score=" + timeFillScore(dc, bestFont, true));
                    }
                } else if (DEBUG_BOUNDS) {
                    System.println("TIME try " + faces[fi] + " none fit");
                }
                fi += 1;
            }
            if (mTimeVector) {
                timeNudgeDown(dc);
                return;
            }
        }

        var fonts = [];
        var names = [];
        if (Graphics has :FONT_NUMBER_THAI_HOT) {
            fonts.add(Graphics.FONT_NUMBER_THAI_HOT);
            names.add("number-thai-hot");
        }
        fonts.add(Graphics.FONT_NUMBER_HOT);
        names.add("number-hot");
        fonts.add(Graphics.FONT_NUMBER_MEDIUM);
        names.add("number-medium");
        fonts.add(Graphics.FONT_NUMBER_MILD);
        names.add("number-mild");
        for (var i = 0; i < fonts.size(); i += 1) {
            if (acceptTimeFont(dc, fonts[i], false, names[i], 0)) {
                timeNudgeDown(dc);
                return;
            }
        }
        mTimeY = timeYForFont(dc, mTimeFont, false);
        timeNudgeDown(dc);
    }

    function onEnterSleep() {
        mAwake = false;
        WatchUi.requestUpdate();
    }

    function onExitSleep() {
        mAwake = true;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc) {
        if (dc.getWidth() != mW || dc.getHeight() != mH) {
            onLayout(dc);
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        if (mAwake) {
            drawFull(dc);
        } else {
            drawLowPower(dc);
        }
    }

    // ------------------------------------------------------------------
    // Scaling / drawing helpers
    // ------------------------------------------------------------------
    function sx(v) {
        return (v * mW / 1024.0 + 0.5).toNumber();
    }

    function sy(v) {
        return (v * mH / 1024.0 + 0.5).toNumber();
    }

    function setC(dc, c) {
        dc.setColor(c, Graphics.COLOR_TRANSPARENT);
    }

    function ln(dc, x1, y1, x2, y2) {
        dc.drawLine(sx(x1), sy(y1), sx(x2), sy(y2));
    }

    function rectF(dc, x1, y1, x2, y2) {
        dc.fillRectangle(sx(x1), sy(y1), sx(x2) - sx(x1), sy(y2) - sy(y1));
        chkBox("rect", sx(x1), sy(y1), sx(x2), sy(y2));
    }

    function rectO(dc, x1, y1, x2, y2) {
        dc.drawRectangle(sx(x1), sy(y1), sx(x2) - sx(x1), sy(y2) - sy(y1));
    }

    function clip(dc, x1, y1, x2, y2) {
        dc.setClip(sx(x1), sy(y1), sx(x2) - sx(x1), sy(y2) - sy(y1));
    }

    function txt(dc, x, y, font, s, just) {
        dc.drawText(sx(x), sy(y), font, s, just | Graphics.TEXT_JUSTIFY_VCENTER);
        if (DEBUG_BOUNDS) {
            var w = dc.getTextWidthInPixels(s, font);
            var h = (dc.getFontHeight(font) * 0.8).toNumber();
            var hj = just & 3;
            var left = sx(x) - w;
            if (hj == Graphics.TEXT_JUSTIFY_CENTER) {
                left = sx(x) - w / 2;
            } else if (hj == Graphics.TEXT_JUSTIFY_LEFT) {
                left = sx(x);
            }
            chkBox("text '" + s + "'", left, sy(y) - h / 2, left + w, sy(y) + h / 2);
        }
    }

    // Debug: log a device-pixel box whose corners come within 7 px of the round edge.
    function chkBox(name, x1, y1, x2, y2) {
        if (!DEBUG_BOUNDS) {
            return;
        }
        var c = mW / 2;
        var lim = c - 7;
        var xs = [x1, x2];
        var ys = [y1, y2];
        for (var i = 0; i < 2; i += 1) {
            for (var j = 0; j < 2; j += 1) {
                var dx = xs[i] - c;
                var dy = ys[j] - c;
                if (dx * dx + dy * dy > lim * lim) {
                    System.println("BOUNDS: " + name + " corner (" + xs[i] + "," + ys[j] + ") r=" + Math.sqrt(dx * dx + dy * dy).toNumber());
                    return;
                }
            }
        }
    }

    function poly(dc, pts as Lang.Array<Lang.Array>, fill, outline) {
        var n = pts.size();
        var sp = new [n];
        for (var i = 0; i < n; i += 1) {
            var pt = pts[i];
            sp[i] = [sx(pt[0]), sy(pt[1])];
        }
        if (fill != null) {
            setC(dc, fill);
            dc.fillPolygon(sp);
        }
        if (outline != null) {
            setC(dc, outline);
            for (var j = 0; j < n; j += 1) {
                var k = (j + 1) % n;
                dc.drawLine(sp[j][0], sp[j][1], sp[k][0], sp[k][1]);
            }
        }
    }

    function diamond(dc, x, y, r, fill, outline) {
        poly(dc, [[x, y - r], [x + r, y], [x, y + r], [x - r, y]], fill, outline);
    }

    // Point at angle a (degrees from straight up, clockwise) and radius r from (cx, cy).
    function polarX(cx, a, r) {
        return cx + r * Math.sin(Math.toRadians(a));
    }

    function polarY(cy, a, r) {
        return cy - r * Math.cos(Math.toRadians(a));
    }

    // Rightmost device x still inside a circle of radius r at this y.
    function circleMaxX(cx, cy, r, y) {
        var dy = y - cy;
        var t = r * r - dy * dy;
        if (t <= 0) {
            return cx.toNumber();
        }
        return (cx + Math.sqrt(t)).toNumber();
    }

    function wrap360(d) {
        var v = d % 360;
        if (v < 0) {
            v += 360;
        }
        return v;
    }

    // ------------------------------------------------------------------
    // Data (everything null-checked; returns null when unavailable)
    // ------------------------------------------------------------------
    function newestSample(iter) {
        if (iter == null) {
            return null;
        }
        var smp = iter.next();
        if (smp != null && smp.data != null) {
            return smp.data;
        }
        return null;
    }

    function getHeartRate() {
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeartRate != null) {
            return info.currentHeartRate;
        }
        if (ActivityMonitor has :getHeartRateHistory) {
            var it = ActivityMonitor.getHeartRateHistory(1, true);
            if (it != null) {
                var smp = it.next();
                if (smp != null && smp.heartRate != null && smp.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                    return smp.heartRate;
                }
            }
        }
        return null;
    }

    function getBattery() {
        var st = System.getSystemStats();
        if (st != null && st.battery != null) {
            return st.battery.toNumber();
        }
        return null;
    }

    function getSteps() {
        var am = ActivityMonitor.getInfo();
        if (am != null && am.steps != null) {
            return am.steps;
        }
        return null;
    }



    // Altitude in the watch's elevation units (feet or metres).
    function getAltitude() {
        var m = null;
        var info = Activity.getActivityInfo();
        if (info != null && info.altitude != null) {
            m = info.altitude;
        } else if ((Toybox has :SensorHistory) && (SensorHistory has :getElevationHistory)) {
            m = newestSample(SensorHistory.getElevationHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}));
        }
        if (m == null) {
            return null;
        }
        var metric = false;
        var ds = System.getDeviceSettings();
        if (ds != null && (ds has :elevationUnits) && ds.elevationUnits == System.UNIT_METRIC) {
            metric = true;
        }
        if (metric) {
            return m.toNumber();
        }
        return (m * 3.28084).toNumber();
    }

    // Sea-level pressure (QNH) in hPa. Uses the device's mean sea level value,
    // else reduces ambient pressure to sea level with altitude; null if neither.
    (:legacy) function getQnhHpa() {
        var info = Activity.getActivityInfo();
        var amb = null;
        var altM = null;
        if (info != null) {
            if (info.meanSeaLevelPressure != null) {
                return (info.meanSeaLevelPressure / 100.0 + 0.5).toNumber();
            }
            amb = info.ambientPressure;
            altM = info.altitude;
        }
        if (amb == null && (Toybox has :SensorHistory) && (SensorHistory has :getPressureHistory)) {
            amb = newestSample(SensorHistory.getPressureHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}));
        }
        if (altM == null && (Toybox has :SensorHistory) && (SensorHistory has :getElevationHistory)) {
            altM = newestSample(SensorHistory.getElevationHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}));
        }
        if (amb != null && altM != null) {
            var q = amb * Math.pow(1.0 - 0.0065 * altM / 288.15, -5.25588) / 100.0;
            if (q > 870 && q < 1090) {
                return (q + 0.5).toNumber();
            }
        }
        return null;
    }

    function getBodyBattery() {
        if ((Toybox has :SensorHistory) && (SensorHistory has :getBodyBatteryHistory)) {
            var b = newestSample(SensorHistory.getBodyBatteryHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}));
            if (b != null) {
                return b.toNumber();
            }
        }
        return null;
    }

    // Current temperature in deg C: phone weather, else the watch's own sensor history.
    function getTempC() {
        if (Toybox has :Weather) {
            var cc = Weather.getCurrentConditions();
            if (cc != null && cc.temperature != null) {
                return cc.temperature.toFloat();
            }
        }
        if ((Toybox has :SensorHistory) && (SensorHistory has :getTemperatureHistory)) {
            var t = newestSample(SensorHistory.getTemperatureHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}));
            if (t != null) {
                return t.toFloat();
            }
        }
        return null;
    }

    // Start of the top heart-rate zone; fallback 220 - age, else 185.
    // [zone 4 start, zone 5 start] in bpm from the user's generic HR zones;
    // fallback 80% / 90% of max HR (220 - age, else 185).
    function getHrZoneBounds() as Lang.Array<Lang.Number> {
        var maxHr = 185;
        if (Toybox has :UserProfile) {
            var z = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
            if (z != null && z.size() >= 6 && z[3] != null && z[4] != null && z[3] > 0 && z[4] > z[3]) {
                return [z[3], z[4]];
            }
            var prof = UserProfile.getProfile();
            if (prof != null && prof.birthYear != null) {
                var age = Gregorian.info(Time.now(), Time.FORMAT_SHORT).year - prof.birthYear;
                if (age > 5 && age < 110) {
                    maxHr = 220 - age;
                }
            }
        }
        return [(maxHr * 8) / 10, (maxHr * 9) / 10];
    }

    // Wind from phone weather as "DDD/SS" (degrees / knots), else "---/--".
    function windString() {
        if (Toybox has :Weather) {
            var cc = Weather.getCurrentConditions();
            if (cc != null && cc.windBearing != null && cc.windSpeed != null) {
                var b = cc.windBearing.toNumber() % 360;
                if (b < 0) {
                    b += 360;
                }
                if (b == 0) {
                    b = 360;
                }
                var kt = (cc.windSpeed * 1.944 + 0.5).toNumber();
                return b.format("%03d") + "/" + kt.format("%02d");
            }
        }
        return "---/--";
    }

    function getRestingHr() {
        if (Toybox has :UserProfile) {
            var prof = UserProfile.getProfile();
            if (prof != null && (prof has :restingHeartRate) && prof.restingHeartRate != null && prof.restingHeartRate > 0) {
                return prof.restingHeartRate;
            }
        }
        return 50;
    }

    // Always 24-hour HH:MM with a leading zero, ignoring the watch 12/24h setting.
    function timeString() {
        var ct = System.getClockTime();
        return ct.hour.format("%02d") + ":" + ct.min.format("%02d");
    }

    // Draw HH:MM as four fixed-width digit cells, ink-centred, with the colon
    // ink on x and equal visible gaps from the colon ink to the HH / MM cells.
    function drawTimeText(dc, x, y, color) {
        if (mTimeCellW <= 0) {
            measureTimeGlyphs(dc);
        }
        var hm = hourMinNow();
        var hr = hm[0];
        var mn = hm[1];
        var h1 = (hr / 10).toNumber();
        var h2 = hr - 10 * h1;
        var m1 = (mn / 10).toNumber();
        var m2 = mn - 10 * m1;
        var font = mTimeFont;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var inkW = mColonInkR - mColonInkL;
        var gap = (mColonAdv - inkW) / 2.0;
        if (gap < 0) {
            gap = 0;
        }
        var cL = x - inkW / 2.0;
        var cR = cL + inkW;
        var h2Cell = cL - gap - mTimeCellW;
        var h1Cell = h2Cell - mTimeCellW;
        var m1Cell = cR + gap;
        var m2Cell = m1Cell + mTimeCellW;
        setC(dc, color);
        var h1Pen = snapPenX(digitPenX(h1Cell, h1), x);
        var h2Pen = snapPenX(digitPenX(h2Cell, h2), x);
        var m1Pen = snapPenX(digitPenX(m1Cell, m1), x);
        var m2Pen = snapPenX(digitPenX(m2Cell, m2), x);
        dc.drawText(snapPenX(colonPenX(x), x), y, font, ":", just);
        dc.drawText(h1Pen, y, font, "" + h1, just);
        dc.drawText(h2Pen, y, font, "" + h2, just);
        dc.drawText(m1Pen, y, font, "" + m1, just);
        dc.drawText(m2Pen, y, font, "" + m2, just);
        if (DEBUG_BOUNDS && color == C_GREEN) {
            var h2InkR = h2Pen + mDigitInkR[h2];
            var m1InkL = m1Pen + mDigitInkL[m1];
            System.println("TIME layout x=" + x + " gapL=" + (cL - h2InkR) + " gapR=" + (m1InkL - cR) + " cells " + h1Cell + "," + h2Cell + "," + m1Cell + "," + m2Cell);
        }
    }

    // ------------------------------------------------------------------
    // Full (awake) face
    // ------------------------------------------------------------------
    function drawFull(dc) {
        if (TIME_ZOOM) {
            drawTime(dc);
            return;
        }
        var steps = getSteps();
        var hr = getHeartRate();

        // Thin outer ring
        setC(dc, C_RING);
        dc.setPenWidth(2);
        dc.drawCircle(mW / 2, mH / 2, mW / 2 - 3);

        drawAttitude(dc);
        drawBankScale(dc);
        drawTime(dc);
        drawHeader(dc, steps, getBattery(), hr);
        drawHrTape(dc, hr);
        drawAltTape(dc, getAltitude());
        drawVsi(dc, getBodyBattery());
        drawDate(dc);
        drawQnh(dc, getQnhHpa());
        drawLatDev(dc);
        drawTempTape(dc, getTempC());
    }

    function drawAttitude(dc) {
        var acx = sx(510);
        var acy = sy(500 + ATT_DY);
        var ar = sx(265);
        var cy = 500 + ATT_DY;

        // Sky / ground sphere (level attitude)
        setC(dc, C_SKY);
        dc.fillCircle(acx, acy, ar);
        dc.setClip(0, acy, mW, mH - acy);
        setC(dc, C_GROUND);
        dc.fillCircle(acx, acy, ar);
        dc.clearClip();

        // Pitch ladder: 7.5 mockup px per degree. [y, half width, label]
        var rows = [
            [481 + ATT_DY, 12, null], [462 + ATT_DY, 25, null], [444 + ATT_DY, 12, null], [425 + ATT_DY, 60, "10"],
            [519 + ATT_DY, 12, null], [538 + ATT_DY, 25, null], [556 + ATT_DY, 12, null], [575 + ATT_DY, 60, "10"],
            [594 + ATT_DY, 12, null], [612 + ATT_DY, 25, null], [631 + ATT_DY, 12, null], [650 + ATT_DY, 60, "20"]
        ];
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        for (var i = 0; i < rows.size(); i += 1) {
            var r = rows[i];
            ln(dc, 510 - r[1], r[0], 510 + r[1], r[0]);
            if (r[2] != null) {
                txt(dc, 510 - r[1] - 8, r[0], mSmallFont, r[2], Graphics.TEXT_JUSTIFY_RIGHT);
                txt(dc, 510 + r[1] + 8, r[0], mSmallFont, r[2], Graphics.TEXT_JUSTIFY_LEFT);
            }
        }

        // Horizon
        dc.setPenWidth(3);
        ln(dc, 248, cy, 772, cy);

        // Green flight-director bars
        setC(dc, C_GREEN);
        dc.setPenWidth(2);
        ln(dc, 510, 245 + ATT_DY, 510, 755 + ATT_DY);
        ln(dc, 395, 497 + ATT_DY, 625, 497 + ATT_DY);

        // Green double ticks on the sphere edge at +/-45 deg
        for (var s = -1; s <= 1; s += 2) {
            for (var o = -3; o <= 3; o += 6) {
                var ga = s * (45 + o);
                ln(dc, polarX(510, ga, 250), polarY(cy, ga, 250), polarX(510, ga, 275), polarY(cy, ga, 275));
            }
        }

        // Aircraft symbol (yellow outline, black fill)
        dc.setPenWidth(2);
        poly(dc, [[300, 492 + ATT_DY], [385, 492 + ATT_DY], [385, 535 + ATT_DY], [371, 535 + ATT_DY], [371, 506 + ATT_DY], [300, 506 + ATT_DY]], Graphics.COLOR_BLACK, C_YELLOW);
        poly(dc, [[720, 492 + ATT_DY], [635, 492 + ATT_DY], [635, 535 + ATT_DY], [649, 535 + ATT_DY], [649, 506 + ATT_DY], [720, 506 + ATT_DY]], Graphics.COLOR_BLACK, C_YELLOW);
        poly(dc, [[502, 492 + ATT_DY], [518, 492 + ATT_DY], [518, 508 + ATT_DY], [502, 508 + ATT_DY]], Graphics.COLOR_BLACK, C_YELLOW);
    }

    function drawBankScale(dc) {
        var angles = [-45, -30, -20, -10, 10, 20, 30, 45];
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        for (var i = 0; i < angles.size(); i += 1) {
            var a = angles[i];
            var aa = (a < 0) ? -a : a;
            if (aa == 45) {
                var qx = polarX(510, a, 290);
                var qy = polarY(500 + ATT_DY, a, 290);
                rectO(dc, qx - 6, qy - 6, qx + 6, qy + 6);
            } else {
                var len = (aa == 30) ? 32 : 18;
                ln(dc, polarX(510, a, 272), polarY(500 + ATT_DY, a, 272), polarX(510, a, 272 + len), polarY(500 + ATT_DY, a, 272 + len));
            }
        }
        // Fixed bank index (down triangle) and roll pointer (up trapezoid)
        poly(dc, [[490, 186 + ATT_DY], [530, 186 + ATT_DY], [510, 214 + ATT_DY]], C_YELLOW, null);
        poly(dc, [[503, 236 + ATT_DY], [517, 236 + ATT_DY], [528, 258 + ATT_DY], [492, 258 + ATT_DY]], C_YELLOW, null);
        chkBox("bank triangle", sx(490), sy(186 + ATT_DY), sx(530), sy(214 + ATT_DY));
    }

    function drawTimeOutlined(dc, x, y) {
        for (var dx = -2; dx <= 2; dx += 2) {
            for (var dy = -2; dy <= 2; dy += 2) {
                if (dx != 0 || dy != 0) {
                    drawTimeText(dc, x + dx, y + dy, Graphics.COLOR_BLACK);
                }
            }
        }
        drawTimeText(dc, x, y, C_GREEN);
    }

    function drawTime(dc) {
        var x = sx(510);
        var y = timeCenterY(dc);
        if (TIME_ZOOM) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            if (MEASURE_GLYPHS) {
                var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
                var glyphs = "0123456789:";
                var i = 0;
                var step = 40;
                setC(dc, 0xFF0000);
                dc.setPenWidth(1);
                dc.drawLine(70, 0, 70, mH);
                dc.drawLine(207, 0, 207, mH);
                setC(dc, C_GREEN);
                while (i < glyphs.length()) {
                    var row = 0;
                    var col = i;
                    if (i >= 6) {
                        row = 1;
                        col = i - 6;
                    }
                    var px = 70 + col * step;
                    var py = 140 + row * 80;
                    var ch = glyphs.substring(i, i + 1);
                    dc.drawText(px, py, mTimeFont, ch, just);
                    if (DEBUG_BOUNDS) {
                        System.println("MEASURE x=" + px + " y=" + py + " ch=" + ch + " adv=" + dc.getTextWidthInPixels(ch, mTimeFont));
                    }
                    i += 1;
                }
                return;
            }
            setC(dc, 0x303030);
            dc.setPenWidth(1);
            dc.drawLine(x, 0, x, mH);
            var samples = [[11, 11], [8, 8], [14, 12], [20, 47]];
            var h = timeVisualHeight(dc, mTimeFont, mTimeVector);
            var step = h + 16;
            var y0 = (mH / 2).toNumber() - (step * 3) / 2;
            var i = 0;
            while (i < 4) {
                mTimeOverrideHour = samples[i][0];
                mTimeOverrideMin = samples[i][1];
                drawTimeOutlined(dc, x, y0 + i * step);
                i += 1;
            }
            mTimeOverrideHour = -1;
            mTimeOverrideMin = -1;
            return;
        }
        drawTimeOutlined(dc, x, y);
        if (DEBUG_BOUNDS) {
            var w = timeMaxWidth(dc, mTimeFont);
            var h = timeVisualHeight(dc, mTimeFont, mTimeVector);
            var sphereTop = sy(500 + ATT_DY) - sx(265);
            var pitch10 = timePitch10Y();
            var top = y - h / 2.0 - 2;
            var bot = y + h / 2.0 + 2;
            var acy = sy(500 + ATT_DY);
            var ar = sx(265);
            var half = w / 2.0 + 2;
            var sideTop = acy - Math.sqrt(ar * ar - half * half);
            System.println("TIME face=" + mTimeFace + " size=" + mTimeSize + " vector=" + mTimeVector + " visH=" + h + " w=" + w + " y=" + y + " top=" + top + " bot=" + bot + " sphereTopC=" + sphereTop + " sphereTopSide=" + sideTop + " gapSide=" + (top - sideTop) + " pitch10=" + pitch10 + " gap10=" + (pitch10 - bot) + " slotTop=" + timeSlotTop() + " slotBot=" + timeSlotBottom(dc));
            chkBox("time", x - w / 2, top, x + w / 2, bot);
        }
    }

    // Title lettering drawn in code: heavy, wide geometric capitals (original letterforms),
    // pure white on black. Device pixels: 144 x 24, stroke ~7 (0.28 x cap), 3 px spacing.
    var mTitleBmp = null;

    function drawTitle(dc) {
        if (TITLE_STYLE == 2) {
            if (mTitleBmp == null) {
                mTitleBmp = WatchUi.loadResource(Rez.Drawables.TitleImage);
            }
            var bw = mTitleBmp.getWidth();
            var bh = mTitleBmp.getHeight();
            var bx = (mW / 2 - bw / 2).toNumber();
            var by = (sy(93) - bh / 2).toNumber();
            dc.drawBitmap(bx, by, mTitleBmp);
            chkBox("title image", bx, by, bx + bw, by + bh);
            return;
        }
        if (TITLE_STYLE == 1) {
            var f = Graphics.FONT_LARGE;
            if (dc.getTextWidthInPixels("AIRBUS", f) > 130) {
                f = Graphics.FONT_MEDIUM;
            }
            var tw = dc.getTextWidthInPixels("AIRBUS", f);
            var th = (dc.getFontHeight(f) * 0.8).toNumber();
            setC(dc, Graphics.COLOR_WHITE);
            dc.drawText(mW / 2, sy(93) + 3, f, "AIRBUS", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            chkBox("title text", mW / 2 - tw / 2, sy(93) + 3 - th / 2, mW / 2 + tw / 2, sy(93) + 3 + th / 2);
            return;
        }
        var h = 24;
        var gap = 3;
        var total = 28 + 8 + 23 + 23 + 24 + 23 + gap * 5;
        var x = mW / 2 - total / 2;
        var y = sy(93) - h / 2;
        var x0 = x;
        var W = Graphics.COLOR_WHITE;
        var K = Graphics.COLOR_BLACK;

        // A: wide wedge with a flat top, closed counter and crossbar
        setC(dc, W);
        dc.fillPolygon([[x + 12, y], [x + 16, y], [x + 28, y + h], [x, y + h]]);
        setC(dc, K);
        dc.fillPolygon([[x + 14, y + 9], [x + 17, y + 15], [x + 11, y + 15]]);
        dc.fillPolygon([[x + 10, y + h], [x + 18, y + h], [x + 16, y + 19], [x + 12, y + 19]]);
        x += 28 + gap;

        // I
        setC(dc, W);
        dc.fillRectangle(x, y, 8, h);
        x += 8 + gap;

        // R: stem, squarish bowl, straight diagonal leg
        dc.fillRoundedRectangle(x, y, 23, 15, 3);
        dc.fillRectangle(x, y, 7, h);
        dc.fillPolygon([[x + 9, y + 13], [x + 16, y + 13], [x + 23, y + h], [x + 15, y + h]]);
        setC(dc, K);
        dc.fillRectangle(x + 7, y + 6, 9, 4);
        x += 23 + gap;

        // B: stem, two squarish bowls (lower slightly wider)
        setC(dc, W);
        dc.fillRoundedRectangle(x, y, 21, 13, 3);
        dc.fillRoundedRectangle(x, y + 11, 23, 13, 3);
        dc.fillRectangle(x, y, 7, h);
        setC(dc, K);
        dc.fillRectangle(x + 7, y + 5, 8, 4);
        dc.fillRectangle(x + 7, y + 15, 10, 4);
        x += 23 + gap;

        // U: straight sides, rounded flat-ish bottom
        setC(dc, W);
        dc.fillRectangle(x, y, 7, h - 8);
        dc.fillRectangle(x + 17, y, 7, h - 8);
        dc.fillRoundedRectangle(x, y + h - 14, 24, 14, 6);
        setC(dc, K);
        dc.fillRoundedRectangle(x + 7, y + h - 19, 10, 13, 3);
        x += 24 + gap;

        // S: rounded turns with flat terminals top-right and bottom-left
        setC(dc, W);
        dc.fillRoundedRectangle(x, y, 23, 14, 5);
        setC(dc, K);
        dc.fillRectangle(x + 7, y + 6, 16, 3);
        setC(dc, W);
        dc.fillRoundedRectangle(x, y + 10, 23, 14, 5);
        setC(dc, K);
        dc.fillRectangle(x, y + 15, 16, 3);
        setC(dc, W);
        dc.fillRectangle(x + 12, y, 11, 6);
        dc.fillRectangle(x, y + 18, 11, 6);

        chkBox("title", x0, y, x0 + total, y + h);
    }

    function drawHeader(dc, steps, batt, hr) {
        drawTitle(dc);

        // Status row laid out in device pixels from measured text widths
        var f = mSmallFont;
        var y = sy(170);
        var s1 = "S:" + ((steps != null) ? steps.format("%d") : "--");
        var s2 = (batt != null) ? batt.format("%d") + "%" : "--%";
        var s3 = windString();
        var w1 = dc.getTextWidthInPixels(s1, f);
        var w2 = dc.getTextWidthInPixels(s2, f);
        var w3 = dc.getTextWidthInPixels(s3, f);
        var gap = 5;
        var iconW = 18;
        var total = w1 + gap + 1 + gap + iconW + 3 + w2 + gap + 1 + gap + w3;
        var x = mW / 2 - total / 2;
        var x0 = x;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

        setC(dc, C_GREEN);
        dc.drawText(x, y, f, s1, just);
        x += w1 + gap;
        var sep1 = x;
        x += 1 + gap;

        // Battery icon
        dc.setPenWidth(1);
        dc.drawRectangle(x, y - 5, 15, 11);
        dc.fillRectangle(x + 15, y - 2, 3, 5);
        var b = (batt != null) ? batt : 0;
        if (b > 100) {
            b = 100;
        }
        if (b > 0) {
            dc.fillRectangle(x + 2, y - 3, (11 * b / 100) + 1, 7);
        }
        x += iconW + 3;
        dc.drawText(x, y, f, s2, just);
        x += w2 + gap;
        var sep2 = x;
        x += 1 + gap;
        dc.drawText(x, y, f, s3, just);

        setC(dc, C_RING);
        dc.drawLine(sep1, y - 7, sep1, y + 8);
        dc.drawLine(sep2, y - 7, sep2, y + 8);
        var fh = dc.getFontHeight(f);
        var hh = (fh * 0.4).toNumber();
        chkBox("header row", x0, y - hh, x0 + total, y + hh);
        if (DEBUG_BOUNDS) {
            var headerBot = y + 6;
            if (y + hh > headerBot) {
                headerBot = y + hh;
            }
            var triTop = sy(186 + ATT_DY);
            var titleBot = sy(93) + 12;
            System.println("GAP title->header=" + (y - hh - titleBot) + " header->triangle=" + (triTop - headerBot) + " fontH=" + fh);
        }
    }

    // Left tape: heart rate (bpm), 4 mockup px per bpm, moving with the value.
    (:legacy) function drawHrTape(dc, hr) {
        var x1 = 118;
        var x2 = 232;
        var y1 = 262;
        var y2 = 738;
        var mid = 497;
        var rest = getRestingHr();
        var zones = getHrZoneBounds();
        var z4 = zones[0];
        var z5 = zones[1];
        var v = (hr != null) ? hr : rest;
        if (v < 40) {
            v = 40;
        }
        if (v > 200) {
            v = 200;
        }
        setC(dc, C_TAPE);
        rectF(dc, x1, y1, x2, y2);

        clip(dc, x1, y1, x2 + 1, y2);
        dc.setPenWidth(2);
        var base = (v / 10) * 10;
        for (var k = base - 70; k <= base + 70; k += 10) {
            if (k < 0) {
                continue;
            }
            var y = mid - (k - v) * 4;
            setC(dc, Graphics.COLOR_WHITE);
            ln(dc, x2 - 22, y, x2, y);
            if (k % 20 == 0 && y >= y1 + 28 && y <= y2 - 28) {
                txt(dc, x1 + 10, y, mSmallFont, k.format("%d"), Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
        // Solid orange strip for zone 4, red/black barber pole for zone 5 and above
        var yZ4 = mid - (z4 - v) * 4;
        var yMax = mid - (z5 - v) * 4;
        setC(dc, C_AMBER);
        rectF(dc, x2 - 16, yMax, x2 - 2, yZ4);
        var n = 0;
        for (var yb = yMax - 13; yb > y1 - 13; yb -= 13) {
            setC(dc, n % 2 == 0 ? C_RED : Graphics.COLOR_BLACK);
            rectF(dc, x2 - 16, yb, x2 - 2, yb + 13);
            n += 1;
        }
        // Amber/black band from resting HR downwards
        var yRest = mid - (rest - v) * 4;
        n = 0;
        for (var yo = yRest; yo < y2; yo += 11) {
            setC(dc, n % 2 == 0 ? C_AMBER : Graphics.COLOR_BLACK);
            rectF(dc, x2 - 16, yo, x2 - 2, yo + 11);
            n += 1;
        }
        dc.clearClip();

        // Amber bracket at resting HR (only while it is on the tape)
        if (yRest > y1 && yRest < y2) {
            var yEnd = (yRest + 53 < y2) ? yRest + 53 : y2;
            setC(dc, C_AMBER);
            dc.setPenWidth(2);
            ln(dc, x2 + 6, yRest, x2 + 6, yEnd);
            ln(dc, x2, yRest, x2 + 6, yRest);
        }

        // White right edge
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        ln(dc, x2, y1, x2, y2);

        // Current HR index: yellow line + blue triangle
        setC(dc, C_YELLOW);
        dc.setPenWidth(3);
        ln(dc, 180, mid, 248, mid);
        ln(dc, 95, mid, 113, mid);
        dc.setPenWidth(2);
        poly(dc, [[233, mid], [253, mid - 12], [253, mid + 12]], null, C_BLUE);

        // Heart icon just below the tape, shifted left of centre to clear the date.
        if (mHeartBmp != null) {
            var hGap = 3;
            var hx = sx(166);
            var hy = sy(y2) + hGap + mHeartBmp.getHeight() / 2;
            drawIconAt(dc, mHeartBmp, hx, hy, "heart icon");
            if (DEBUG_BOUNDS) {
                var iconTop = sy(y2) + hGap;
                var iconBot = iconTop + mHeartBmp.getHeight();
                var dateTop = sy(785) - 8;
                System.println("GAP tape->heart=" + hGap + " heart->date=" + (dateTop - iconBot) + " heart " + hx + "," + hy);
            }
        }
    }

    (:legacy) function drawAltTape(dc, alt) {
        var x1 = 775;
        var x2 = 905;
        var y1 = 262;
        var y2 = 738;
        var mid = 497;
        var a = (alt != null) ? alt : 0;
        // Taller, slightly wider readout so the digits have padding on all sides.
        var boxY1 = 440;
        var boxY2 = 554;
        var bx1 = 756;
        var bx2 = x2;
        var pxPer100 = 86;

        setC(dc, C_TAPE);
        rectF(dc, x1, y1, x2, y2);

        // Scrolling tape: 0.86 mockup px per unit (~35 device px per 100) so
        // graduation labels are not packed against each other.
        var labelPad = 42;
        clip(dc, x1, y1, x2, y2);
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        var base = (a / 100.0).toNumber() * 100;
        for (var k = base - 500; k <= base + 500; k += 100) {
            var y = mid - ((k - a) * pxPer100) / 100;
            if (y < y1 - 8 || y > y2 + 8) {
                continue;
            }
            ln(dc, x2 - 24, y, x2, y);
            if (y >= y1 + labelPad && y <= y2 - labelPad && (y < boxY1 - 16 || y > boxY2 + 16)) {
                txt(dc, x1 + 8, y, mSmallFont, k.format("%d"), Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
        dc.clearClip();

        // Magenta target diamond + yellow reference line
        dc.setPenWidth(2);
        diamond(dc, 740, mid, 14, null, C_MAGENTA);
        setC(dc, C_YELLOW);
        dc.setPenWidth(3);
        ln(dc, 755, mid, 765, mid);

        // Readout box sits over the tape centre and stops at the tape's right edge
        // so it cannot collide with the Body Battery scale.
        setC(dc, Graphics.COLOR_BLACK);
        rectF(dc, bx1, boxY1, bx2, boxY2);
        setC(dc, C_YELLOW);
        dc.setPenWidth(2);
        rectO(dc, bx1, boxY1, bx2, boxY2);
        setC(dc, C_GREEN);
        var s = (alt != null) ? alt.format("%d") : "---";
        var maxW = sx(bx2) - sx(bx1) - 16;
        var maxH = sy(boxY2) - sy(boxY1) - 14;
        var font = Graphics.FONT_TINY;
        if (dc.getTextWidthInPixels(s, Graphics.FONT_SMALL) <= maxW && dc.getFontHeight(Graphics.FONT_SMALL) <= maxH) {
            font = Graphics.FONT_SMALL;
        } else if (dc.getTextWidthInPixels(s, font) > maxW) {
            font = mSmallFont;
        }
        txt(dc, (bx1 + bx2) / 2, mid, font, s, Graphics.TEXT_JUSTIFY_CENTER);
        if (DEBUG_BOUNDS) {
            System.println("alt fontH=" + dc.getFontHeight(font) + " boxH=" + (sy(boxY2) - sy(boxY1)) + " textW=" + dc.getTextWidthInPixels(s, font) + " boxW=" + (sx(bx2) - sx(bx1)) + " tapeW=" + (sx(x2) - sx(x1)) + " w4400=" + dc.getTextWidthInPixels("4400", mSmallFont));
            chkBox("alt readout", sx(bx1), sy(boxY1), sx(bx2), sy(boxY2));
        }

        // Mountain icon just below the tape, shifted right of centre to clear QNH.
        if (mMtnBmp != null) {
            var mGap = 3;
            var mx = sx(863);
            var my = sy(y2) + mGap + mMtnBmp.getHeight() / 2;
            drawIconAt(dc, mMtnBmp, mx, my, "mountain icon");
            if (DEBUG_BOUNDS) {
                var iconTop = sy(y2) + mGap;
                var iconBot = iconTop + mMtnBmp.getHeight();
                var qnhTop = sy(815) - 8;
                System.println("GAP tape->mountain=" + mGap + " mountain->qnh=" + (qnhTop - iconBot) + " mountain " + mx + "," + my);
            }
        }
    }

    // Body Battery shown as a vertical-speed style scale (0 bottom, 100 top)
    function drawVsi(dc, bb) {
        var x1 = 932;
        var x2 = 954;
        var xc = 943;
        var y1 = 380;
        var y2 = 690;
        setC(dc, C_TAPE);
        rectF(dc, x1, y1, x2, y2);
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        for (var i = 0; i <= 10; i += 1) {
            var y = y2 - i * 31;
            var len = (i % 5 == 0) ? 12 : 6;
            ln(dc, x1, y, x1 + len, y);
        }
        if (DEBUG_BOUNDS) {
            var gap = sx(x1) - sx(905);
            System.println("GAP alt tape/readout -> VSI=" + gap + "px");
            chkBox("vsi scale", sx(x1), sy(y1), sx(x2), sy(y2));
        }

        var v = (bb != null) ? bb : 0;
        if (v < 0) {
            v = 0;
        }
        if (v > 100) {
            v = 100;
        }
        var ty = y2 - (v * (y2 - y1)) / 100;
        setC(dc, C_GREEN);
        dc.setPenWidth(3);
        ln(dc, xc, ty, 988, 535);

        // Value box follows the needle. Size it for worst-case "100"/"88"
        // with ~2 px padding inside the outline, clear of the altitude
        // tape/readout and inside the round screen.
        var font = mSmallFont;
        var s = (bb != null) ? bb.format("%02d") : "--";
        var tw = dc.getTextWidthInPixels("100", font);
        var w88 = dc.getTextWidthInPixels("88", font);
        if (w88 > tw) {
            tw = w88;
        }
        var fh = dc.getFontHeight(font);
        // System fonts include leading; digits are shorter than getFontHeight.
        var visH = (fh * 0.65).toNumber();
        if (visH < 10) {
            visH = fh;
        }
        var pad = 2;
        var pen = 2;
        var boxW = tw + 2 * pad + pen;
        var boxH = visH + 2 * pad + pen;

        var by = ty;
        if (by < y1 + 40) {
            by = y1 + 40;
        }
        if (by > y2 - 40) {
            by = y2 - 40;
        }
        var midY = sy(by);
        var top = midY - boxH / 2.0;
        var bot = midY + boxH / 2.0;

        var altRight = sx(905);
        var altTop = sy(440);
        var altBot = sy(554);
        var overlapAlt = (bot > altTop + 1) && (top < altBot - 1);
        var gapAlt = 7;
        if (!overlapAlt) {
            gapAlt = 5;
        }
        var minLeft = altRight + gapAlt;

        var cxw = mW / 2.0;
        var cyw = mH / 2.0;
        var rSafe = cxw - 4;
        var maxRight = circleMaxX(cxw, cyw, rSafe, top);
        var rBot = circleMaxX(cxw, cyw, rSafe, bot);
        if (rBot < maxRight) {
            maxRight = rBot;
        }
        var rMid = circleMaxX(cxw, cyw, rSafe, midY);
        if (rMid < maxRight) {
            maxRight = rMid;
        }

        // Prefer a compact vector font if XTINY + padding cannot fit the sliver.
        var need = tw + 2 * pad + pen;
        if ((maxRight - minLeft) < need && (Graphics has :getVectorFont)) {
            var size = 18;
            while (size >= 12) {
                var vf = Graphics.getVectorFont({:face => ["RobotoCondensedBold", "BionicBold", "Swiss721Bold"], :size => size});
                if (vf != null) {
                    var tw2 = dc.getTextWidthInPixels("100", vf);
                    var w882 = dc.getTextWidthInPixels("88", vf);
                    if (w882 > tw2) {
                        tw2 = w882;
                    }
                    var vis2 = dc.getFontHeight(vf);
                    var bw2 = tw2 + 2 * pad + pen;
                    var bh2 = vis2 + 2 * pad + pen;
                    var top2 = midY - bh2 / 2.0;
                    var bot2 = midY + bh2 / 2.0;
                    var maxR2 = circleMaxX(cxw, cyw, rSafe, top2);
                    var rB2 = circleMaxX(cxw, cyw, rSafe, bot2);
                    if (rB2 < maxR2) {
                        maxR2 = rB2;
                    }
                    if (bw2 <= (maxR2 - minLeft)) {
                        font = vf;
                        tw = tw2;
                        visH = vis2;
                        boxW = bw2;
                        boxH = bh2;
                        top = top2;
                        bot = bot2;
                        maxRight = maxR2;
                        break;
                    }
                }
                size -= 1;
            }
        }

        var left = sx(x2) + 3;
        if (left < minLeft) {
            left = minLeft;
        }
        var right = left + boxW;
        if (right > maxRight) {
            right = maxRight;
            left = right - boxW;
            if (left < minLeft) {
                left = minLeft;
            }
        }

        setC(dc, Graphics.COLOR_BLACK);
        dc.fillRectangle(left, top, right - left, bot - top);
        setC(dc, C_GREEN);
        dc.setPenWidth(pen);
        dc.drawRectangle(left, top, right - left, bot - top);
        setC(dc, C_GREEN);
        dc.drawText((left + right) / 2, midY, font, s, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (DEBUG_BOUNDS) {
            chkBox("vsi value", left, top, right, bot);
            System.println("VSI val s=" + s + " tw100/88=" + tw + " visH=" + visH + " fh=" + fh + " box=" + left + "," + top + "-" + right + "," + bot + " boxW=" + (right - left) + " boxH=" + (bot - top) + " need=" + (tw + 2 * pad + pen) + " gapAlt=" + (left - altRight) + " maxRight=" + maxRight + " minLeft=" + minLeft + " overlapAlt=" + overlapAlt + " textW=" + dc.getTextWidthInPixels(s, font));
        }
    }

    function drawDate(dc) {
        var today = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var month = today.month.toString().toUpper();
        var day = info.day.format("%02d");
        var year = (info.year / 100).format("%02d") + "." + (info.year % 100).format("%02d");
        setC(dc, C_PURPLE);
        txt(dc, 200, 785, mSmallFont, month + " " + day, Graphics.TEXT_JUSTIFY_LEFT);
        txt(dc, 200, 833, mSmallFont, year, Graphics.TEXT_JUSTIFY_LEFT);
    }

    function drawQnh(dc, hpa) {
        setC(dc, C_BLUE);
        var v = (hpa != null) ? hpa.format("%4d") : "----";
        txt(dc, 770, 815, mSmallFont, "QNH " + v, Graphics.TEXT_JUSTIFY_CENTER);
    }

    function drawLatDev(dc) {
        var y = 815;
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        var xs = [410, 460, 510, 560, 610];
        for (var i = 0; i < xs.size(); i += 1) {
            if (xs[i] != 510) {
                dc.drawCircle(sx(xs[i]), sy(y), sx(8));
            }
        }
        diamond(dc, 510, y, 14, null, C_MAGENTA);
        setC(dc, C_YELLOW);
        dc.setPenWidth(3);
        ln(dc, 510, y - 20, 510, y + 20);
    }

    // ------------------------------------------------------------------
    // Low-power (AMOLED always-on): mostly black, few lit pixels, shifted
    // each minute to avoid burn-in.
    // Bottom tape: temperature. Shows current-1 | [current] | current+1 with minor ticks.
    function drawTempTape(dc, tC) {
        var statute = (System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE);
        var t = null;
        if (tC != null) {
            t = statute ? tC * 9.0 / 5.0 + 32.0 : tC;
            t = (t < 0) ? (t - 0.5).toNumber() : (t + 0.5).toNumber();
        }
        var x1 = 310;
        var x2 = 708;
        var y1 = 880;
        var y2 = 940;
        var cxm = 509;
        var ty = (y1 + y2) / 2 + 2;
        setC(dc, C_TAPE);
        rectF(dc, x1, y1, x2, y2);

        // Ticks: major under the side values, minor in between
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        var minor = [-190, -85, 85, 190];
        for (var i = 0; i < minor.size(); i += 1) {
            ln(dc, cxm + minor[i], y1, cxm + minor[i], y1 + 9);
        }
        ln(dc, cxm - 150, y1, cxm - 150, y1 + 12);
        ln(dc, cxm + 150, y1, cxm + 150, y1 + 12);

        // Side values (same sign formatting: minus for negatives, no plus)
        if (t != null) {
            txt(dc, cxm - 150, ty + 4, mSmallFont, (t - 1).format("%d"), Graphics.TEXT_JUSTIFY_CENTER);
            txt(dc, cxm + 150, ty + 4, mSmallFont, (t + 1).format("%d"), Graphics.TEXT_JUSTIFY_CENTER);
        }

        // Yellow index above the tape
        setC(dc, C_YELLOW);
        dc.setPenWidth(3);
        ln(dc, cxm, 860, cxm, 884);

        // Current value boxed on the tape at the index
        var s = ((t != null) ? t.format("%d") : "--") + "\u00B0";
        var tw = dc.getTextWidthInPixels(s, mSmallFont);
        var bw = (tw * 1024 / mW) / 2 + 16;
        setC(dc, Graphics.COLOR_BLACK);
        rectF(dc, cxm - bw, y1 + 2, cxm + bw, y2);
        setC(dc, C_YELLOW);
        dc.setPenWidth(2);
        rectO(dc, cxm - bw, y1 + 2, cxm + bw, y2);
        setC(dc, C_GREEN);
        txt(dc, cxm, ty, mSmallFont, s, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // ------------------------------------------------------------------
    function drawLowPower(dc) {
        var m = System.getClockTime().min;
        var ox = ((m % 5) - 2) * 2;
        var oy = (((m / 5) % 5) - 2) * 2;
        var acx = sx(510) + ox;
        var acy = sy(500 + ATT_DY) + oy;

        dc.setPenWidth(1);
        setC(dc, 0x404040);
        dc.drawCircle(acx, acy, sx(265));
        dc.drawLine(acx - sx(250), acy, acx - sx(150), acy);
        dc.drawLine(acx + sx(150), acy, acx + sx(250), acy);

        setC(dc, 0x806800);
        dc.drawLine(acx - sx(210), acy, acx - sx(125), acy);
        dc.drawLine(acx - sx(125), acy, acx - sx(125), acy + sy(35));
        dc.drawLine(acx + sx(125), acy, acx + sx(210), acy);
        dc.drawLine(acx + sx(125), acy, acx + sx(125), acy + sy(35));

        drawTimeText(dc, acx, timeCenterY(dc) + oy, 0x00C000);
    }

    // Same as getQnhHpa, but for devices whose Activity.Info lacks the
    // pressure fields (e.g. vivoactive 5/6, which have no barometer): reading
    // a missing field raises "Symbol Not Found". epix2 keeps the legacy copy
    // above so its build stays byte-identical (see monkey.jungle).
    (:safe) function getQnhHpa() {
        var info = Activity.getActivityInfo();
        var amb = null;
        var altM = null;
        if (info != null) {
            if ((info has :meanSeaLevelPressure) && info.meanSeaLevelPressure != null) {
                return (info.meanSeaLevelPressure / 100.0 + 0.5).toNumber();
            }
            if (info has :ambientPressure) {
                amb = info.ambientPressure;
            }
            if (info has :altitude) {
                altM = info.altitude;
            }
        }
        if (amb == null && (Toybox has :SensorHistory) && (SensorHistory has :getPressureHistory)) {
            amb = newestSample(SensorHistory.getPressureHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}));
        }
        if (altM == null && (Toybox has :SensorHistory) && (SensorHistory has :getElevationHistory)) {
            altM = newestSample(SensorHistory.getElevationHistory({:period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST}));
        }
        if (amb != null && altM != null) {
            var q = amb * Math.pow(1.0 - 0.0065 * altM / 288.15, -5.25588) / 100.0;
            if (q > 870 && q < 1090) {
                return (q + 0.5).toNumber();
            }
        }
        return null;
    }

    // ---- Device-adapted copies (jungle excludes these on epix2 so it stays byte-identical) ----
    (:safe) function chooseSmallFont(dc) {
        mSmallFont = Graphics.FONT_XTINY;
        var limit = (31 * mH / 416.0 + 0.999).toNumber();
        var wlimit = (48 * mW / 416.0 + 0.999).toNumber();
        var h = dc.getFontHeight(Graphics.FONT_XTINY);
        var w = dc.getTextWidthInPixels("4400", Graphics.FONT_XTINY);
        if ((h <= limit + 1 && w <= wlimit + 3) || !(Graphics has :getVectorFont)) {
            return;
        }
        var size = limit;
        while (size >= 16) {
            var vf = Graphics.getVectorFont({:face => ["RobotoCondensedBold", "BionicBold", "Swiss721Bold", "RobotoRegular"], :size => size});
            if (vf != null && dc.getFontHeight(vf) <= limit && dc.getTextWidthInPixels("4400", vf) <= wlimit) {
                mSmallFont = vf;
                if (DEBUG_BOUNDS) {
                    System.println("SMALLFONT xtinyH=" + h + " limit=" + limit + " vector size=" + size + " h=" + dc.getFontHeight(vf));
                }
                return;
            }
            size -= 1;
        }
    }

    (:safe) function timeVisualHeight(dc, font, isVector) {
        var h = dc.getFontHeight(font);
        if (dc has :getTextDimensions) {
            var dim = dc.getTextDimensions("08:08", font);
            if (dim != null && dim.size() > 1 && dim[1] > 0 && dim[1] < h) {
                h = dim[1];
            }
        }
        if (isVector) {
            return h;
        }
        var v = (h * 0.58).toNumber();
        if (v < 16) {
            v = h;
        }
        return v;
    }

    (:safe) function timeYForFont(dc, font, isVector) {
        var h = timeVisualHeight(dc, font, isVector);
        var bottom = timeSlotBottom(dc);
        if (!isVector) {
            // Number fonts have no descender room: keep the ink (plus 2 px
            // outline) clear of the "10" pitch labels' real ink top.
            var lb = (timePitch10Y() - 0.30 * dc.getFontHeight(mSmallFont) - 5).toNumber();
            if (lb < bottom) {
                bottom = lb;
            }
        }
        return (bottom - h / 2.0).toNumber();
    }

    (:safe) function drawHrTape(dc, hr) {
        var x1 = 118;
        var x2 = 232;
        var y1 = 262;
        var y2 = 738;
        var mid = 497;
        var rest = getRestingHr();
        var zones = getHrZoneBounds();
        var z4 = zones[0];
        var z5 = zones[1];
        var v = (hr != null) ? hr : rest;
        if (v < 40) {
            v = 40;
        }
        if (v > 200) {
            v = 200;
        }
        setC(dc, C_TAPE);
        rectF(dc, x1, y1, x2, y2);

        clip(dc, x1, y1, x2 + 1, y2);
        var tickX = x2 - 22;
        var labX = x1 + 10;
        var needX = labX + dc.getTextWidthInPixels("000", mSmallFont) * 1024.0 / mW + 6;
        if (needX - tickX > 20) {
            labX = x1 + 2;
            tickX = needX - 8;
            if (tickX > x2 - 8) {
                tickX = x2 - 8;
            }
        }
        dc.setPenWidth(2);
        var base = (v / 10) * 10;
        for (var k = base - 70; k <= base + 70; k += 10) {
            if (k < 0) {
                continue;
            }
            var y = mid - (k - v) * 4;
            setC(dc, Graphics.COLOR_WHITE);
            ln(dc, tickX, y, x2, y);
            if (k % 20 == 0 && y >= y1 + 28 && y <= y2 - 28) {
                txt(dc, labX, y, mSmallFont, k.format("%d"), Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
        // Solid orange strip for zone 4, red/black barber pole for zone 5 and above
        var yZ4 = mid - (z4 - v) * 4;
        var yMax = mid - (z5 - v) * 4;
        setC(dc, C_AMBER);
        rectF(dc, x2 - 16, yMax, x2 - 2, yZ4);
        var n = 0;
        for (var yb = yMax - 13; yb > y1 - 13; yb -= 13) {
            setC(dc, n % 2 == 0 ? C_RED : Graphics.COLOR_BLACK);
            rectF(dc, x2 - 16, yb, x2 - 2, yb + 13);
            n += 1;
        }
        // Amber/black band from resting HR downwards
        var yRest = mid - (rest - v) * 4;
        n = 0;
        for (var yo = yRest; yo < y2; yo += 11) {
            setC(dc, n % 2 == 0 ? C_AMBER : Graphics.COLOR_BLACK);
            rectF(dc, x2 - 16, yo, x2 - 2, yo + 11);
            n += 1;
        }
        dc.clearClip();

        // Amber bracket at resting HR (only while it is on the tape)
        if (yRest > y1 && yRest < y2) {
            var yEnd = (yRest + 53 < y2) ? yRest + 53 : y2;
            setC(dc, C_AMBER);
            dc.setPenWidth(2);
            ln(dc, x2 + 6, yRest, x2 + 6, yEnd);
            ln(dc, x2, yRest, x2 + 6, yRest);
        }

        // White right edge
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        ln(dc, x2, y1, x2, y2);

        // Current HR index: yellow line + blue triangle
        setC(dc, C_YELLOW);
        dc.setPenWidth(3);
        ln(dc, 180, mid, 248, mid);
        ln(dc, 95, mid, 113, mid);
        dc.setPenWidth(2);
        poly(dc, [[233, mid], [253, mid - 12], [253, mid + 12]], null, C_BLUE);

        // Heart icon just below the tape, shifted left of centre to clear the date.
        if (mHeartBmp != null) {
            var hGap = 3;
            var hx = sx(166);
            var hy = sy(y2) + hGap + mHeartBmp.getHeight() / 2;
            drawIconAt(dc, mHeartBmp, hx, hy, "heart icon");
            if (DEBUG_BOUNDS) {
                var iconTop = sy(y2) + hGap;
                var iconBot = iconTop + mHeartBmp.getHeight();
                var dateTop = sy(785) - 8;
                System.println("GAP tape->heart=" + hGap + " heart->date=" + (dateTop - iconBot) + " heart " + hx + "," + hy);
            }
        }
    }

    (:safe) function drawAltTape(dc, alt) {
        var x1 = 775;
        var x2 = 905;
        var y1 = 262;
        var y2 = 738;
        var mid = 497;
        var a = (alt != null) ? alt : 0;
        // Taller, slightly wider readout so the digits have padding on all sides.
        var boxY1 = 440;
        var boxY2 = 554;
        var bx1 = 756;
        var bx2 = x2;
        var pxPer100 = 86;

        setC(dc, C_TAPE);
        rectF(dc, x1, y1, x2, y2);

        // Scrolling tape: 0.86 mockup px per unit (~35 device px per 100) so
        // graduation labels are not packed against each other.
        var labelPad = 42;
        clip(dc, x1, y1, x2, y2);
        var tickX = x2 - 24;
        var labX = x1 + 8;
        var needX = labX + dc.getTextWidthInPixels("000", mSmallFont) * 1024.0 / mW + 6;
        if (needX - tickX > 20) {
            labX = x1 + 2;
            tickX = needX - 8;
            if (tickX > x2 - 8) {
                tickX = x2 - 8;
            }
        }
        setC(dc, Graphics.COLOR_WHITE);
        dc.setPenWidth(2);
        var base = (a / 100.0).toNumber() * 100;
        for (var k = base - 500; k <= base + 500; k += 100) {
            var y = mid - ((k - a) * pxPer100) / 100;
            if (y < y1 - 8 || y > y2 + 8) {
                continue;
            }
            ln(dc, tickX, y, x2, y);
            if (y >= y1 + labelPad && y <= y2 - labelPad && (y < boxY1 - 16 || y > boxY2 + 16)) {
                txt(dc, labX, y, mSmallFont, k.format("%d"), Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
        dc.clearClip();

        // Magenta target diamond + yellow reference line
        dc.setPenWidth(2);
        diamond(dc, 740, mid, 14, null, C_MAGENTA);
        setC(dc, C_YELLOW);
        dc.setPenWidth(3);
        ln(dc, 755, mid, 765, mid);

        // Readout box sits over the tape centre and stops at the tape's right edge
        // so it cannot collide with the Body Battery scale.
        setC(dc, Graphics.COLOR_BLACK);
        rectF(dc, bx1, boxY1, bx2, boxY2);
        setC(dc, C_YELLOW);
        dc.setPenWidth(2);
        rectO(dc, bx1, boxY1, bx2, boxY2);
        setC(dc, C_GREEN);
        var s = (alt != null) ? alt.format("%d") : "---";
        var maxW = sx(bx2) - sx(bx1) - 16;
        var maxH = sy(boxY2) - sy(boxY1) - 14;
        var font = Graphics.FONT_TINY;
        if (dc.getTextWidthInPixels(s, Graphics.FONT_SMALL) <= maxW && dc.getFontHeight(Graphics.FONT_SMALL) <= maxH) {
            font = Graphics.FONT_SMALL;
        } else if (dc.getTextWidthInPixels(s, font) > maxW) {
            font = mSmallFont;
        }
        txt(dc, (bx1 + bx2) / 2, mid, font, s, Graphics.TEXT_JUSTIFY_CENTER);
        if (DEBUG_BOUNDS) {
            System.println("alt fontH=" + dc.getFontHeight(font) + " boxH=" + (sy(boxY2) - sy(boxY1)) + " textW=" + dc.getTextWidthInPixels(s, font) + " boxW=" + (sx(bx2) - sx(bx1)) + " tapeW=" + (sx(x2) - sx(x1)) + " w4400=" + dc.getTextWidthInPixels("4400", mSmallFont));
            chkBox("alt readout", sx(bx1), sy(boxY1), sx(bx2), sy(boxY2));
        }

        // Mountain icon just below the tape, shifted right of centre to clear QNH.
        if (mMtnBmp != null) {
            var mGap = 3;
            var mx = sx(863);
            var my = sy(y2) + mGap + mMtnBmp.getHeight() / 2;
            drawIconAt(dc, mMtnBmp, mx, my, "mountain icon");
            if (DEBUG_BOUNDS) {
                var iconTop = sy(y2) + mGap;
                var iconBot = iconTop + mMtnBmp.getHeight();
                var qnhTop = sy(815) - 8;
                System.println("GAP tape->mountain=" + mGap + " mountain->qnh=" + (qnhTop - iconBot) + " mountain " + mx + "," + my);
            }
        }
    }
}
