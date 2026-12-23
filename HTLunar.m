#import "HTLunar.h"
#include <math.h>

// Dựa trên các công thức thiên văn quen thuộc (điểm sóc và kinh độ mặt trời, theo Jean Meeus).
static const double kZone = 7.0;

static long julianDay(int d, int m, int y) {
    long a = (14 - m) / 12, yy = y + 4800 - a, mm = m + 12 * a - 3;
    return d + (153 * mm + 2) / 5 + 365 * yy + yy / 4 - yy / 100 + yy / 400 - 32045;
}

// Ngày (giờ Việt Nam) chứa điểm sóc thứ k kể từ 1/1/1900.
static long newMoonDay(long k) {
    double t = k / 1236.85, t2 = t * t, t3 = t2 * t, rad = M_PI / 180;
    double jd = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3
              + 0.00033 * sin((166.56 + 132.87 * t - 0.009173 * t2) * rad);
    double sun = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
    double moon = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
    double node = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
    double c = (0.1734 - 0.000393 * t) * sin(sun * rad) + 0.0021 * sin(2 * sun * rad)
             - 0.4068 * sin(moon * rad) + 0.0161 * sin(2 * moon * rad) - 0.0004 * sin(3 * moon * rad)
             + 0.0104 * sin(2 * node * rad) - 0.0051 * sin((sun + moon) * rad)
             - 0.0074 * sin((sun - moon) * rad) + 0.0004 * sin((2 * node + sun) * rad)
             - 0.0004 * sin((2 * node - sun) * rad) - 0.0006 * sin((2 * node + moon) * rad)
             + 0.0010 * sin((2 * node - moon) * rad) + 0.0005 * sin((2 * moon + sun) * rad);
    double delta = t < -11 ? 0.001 + 0.000839 * t + 0.0002261 * t2 - 0.00000845 * t3 - 0.000000081 * t * t3
                           : -0.000278 + 0.000265 * t + 0.000262 * t2;
    return (long)floor(jd + c - delta + 0.5 + kZone / 24);
}

// Cung hoàng đạo (0-11) của mặt trời lúc 0 giờ ngày jdn.
static int sunSector(long jdn) {
    double t = (jdn - 2451545.5 - kZone / 24) / 36525, t2 = t * t, rad = M_PI / 180;
    double m = 357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
    double l = 280.46645 + 36000.76983 * t + 0.0003032 * t2
             + (1.914600 - 0.004817 * t - 0.000014 * t2) * sin(m * rad)
             + (0.019993 - 0.000101 * t) * sin(2 * m * rad) + 0.000290 * sin(3 * m * rad);
    l = fmod(l, 360);
    if (l < 0) l += 360;
    return (int)(l / 30);
}

// Ngày mồng một của tháng 11 âm (tháng chứa Đông chí).
static long month11(int year) {
    long k = (long)floor((julianDay(31, 12, year) - 2415021) / 29.530588853);
    long day = newMoonDay(k);
    return sunSector(day) >= 9 ? newMoonDay(k - 1) : day;
}

HTLunarDate HTSolarToLunar(int day, int month, int year) {
    long today = julianDay(day, month, year);
    long k = (long)floor((today - 2415021.076998695) / 29.530588853);
    long start = newMoonDay(k + 1);
    if (start > today) start = newMoonDay(k);

    long a11 = month11(year), b11 = a11;
    HTLunarDate result = {0, 0, 0, 0};
    if (a11 >= start) { result.year = year; a11 = month11(year - 1); }
    else { result.year = year + 1; b11 = month11(year + 1); }

    result.day = (int)(today - start + 1);
    int diff = (int)((start - a11) / 29);
    result.month = diff + 11;
    if (b11 - a11 > 365) {      // năm có tháng nhuận: tháng đầu tiên không chứa trung khí
        long k0 = (long)floor((a11 - 2415021.076998695) / 29.530588853 + 0.5);
        int i = 1, last, sector = sunSector(newMoonDay(k0 + i));
        do { last = sector; i++; sector = sunSector(newMoonDay(k0 + i)); } while (sector != last && i < 14);
        int leapDiff = i - 1;
        if (diff >= leapDiff) {
            result.month = diff + 10;
            if (diff == leapDiff) result.leap = 1;
        }
    }
    if (result.month > 12) result.month -= 12;
    if (result.month >= 11 && diff < 4) result.year -= 1;
    return result;
}
