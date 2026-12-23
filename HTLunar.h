#pragma once
// Đổi ngày dương sang ngày âm lịch Việt Nam (múi giờ +7).
typedef struct { int day, month, year, leap; } HTLunarDate;
HTLunarDate HTSolarToLunar(int day, int month, int year);
