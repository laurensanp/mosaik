// Test harness for the Windhawk mod: compiles the mod source unchanged with a
// few stand-ins for the Windhawk API and checks it on its own, without
// Windhawk.
//   harness.exe settings.txt layout   layout math and settings (no windows)
//   harness.exe settings.txt live     real windows and real hotkeys:
//     opens Notepad 3x, presses Ctrl+Alt+W, checks the tiling, presses
//     Ctrl+Alt+R, checks that all are maximized again (needs a desktop)
// settings.txt comes from settings_defaults.py (the mod's default settings).

#include <windows.h>

#include <cstdarg>
#include <cstdio>
#include <fstream>
#include <map>
#include <string>

// ---- Windhawk API stand-ins ----
#define WH_MOD_ID L"mosaik"
#define WH_MOD_VERSION L"1.0"

static void HarnessLog(const wchar_t* fmt, ...) {
    va_list args;
    va_start(args, fmt);
    vfwprintf(stdout, fmt, args);
    va_end(args);
    fwprintf(stdout, L"\n");
    fflush(stdout);
}
#define Wh_Log(fmt, ...) HarnessLog(fmt, ##__VA_ARGS__)

static std::map<std::wstring, std::wstring> g_testSettings;

static std::wstring SettingName(PCWSTR fmt, va_list args) {
    wchar_t name[512];
    vswprintf(name, 512, fmt, args);
    return name;
}

PCWSTR Wh_GetStringSetting(PCWSTR fmt, ...) {
    va_list args;
    va_start(args, fmt);
    std::wstring name = SettingName(fmt, args);
    va_end(args);
    auto it = g_testSettings.find(name);
    return _wcsdup(it == g_testSettings.end() ? L"" : it->second.c_str());
}

void Wh_FreeStringSetting(PCWSTR s) {
    free((void*)s);
}

int Wh_GetIntSetting(PCWSTR fmt, ...) {
    va_list args;
    va_start(args, fmt);
    std::wstring name = SettingName(fmt, args);
    va_end(args);
    auto it = g_testSettings.find(name);
    return it == g_testSettings.end() ? 0 : _wtoi(it->second.c_str());
}

BOOL Wh_SetFunctionHook(void*, void*, void**) {
    return TRUE;
}

// The mod's stored values (Wh_SetStringValue...), in memory.
static std::map<std::wstring, std::wstring> g_values;

size_t Wh_GetStringValue(PCWSTR name, PWSTR buffer, size_t chars) {
    auto it = g_values.find(name);
    if (it == g_values.end() || it->second.size() + 1 > chars) {
        buffer[0] = 0;
        return 0;
    }
    wcscpy(buffer, it->second.c_str());
    return it->second.size();
}

BOOL Wh_SetStringValue(PCWSTR name, PCWSTR value) {
    g_values[name] = value;
    return TRUE;
}

int Wh_GetIntValue(PCWSTR name, int defaultValue) {
    auto it = g_values.find(name);
    return it == g_values.end() ? defaultValue : _wtoi(it->second.c_str());
}

BOOL Wh_SetIntValue(PCWSTR name, int value) {
    g_values[name] = std::to_wstring(value);
    return TRUE;
}

BOOL Wh_DeleteValue(PCWSTR name) {
    g_values.erase(name);
    return TRUE;
}

#include "../mosaik.wh.cpp"

// ---- checks ----
static int g_failures = 0;

#define CHECK(cond, what)                      \
    do {                                       \
        if (!(cond)) {                         \
            HarnessLog(L"FAIL: %ls", L"" what); \
            g_failures++;                      \
        }                                      \
    } while (0)

static bool Overlap(const Slot& a, const Slot& b) {
    return a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] &&
           b[1] < a[1] + a[3];
}

// Shown slots inside the area, readable, no two overlapping (like Test.ps1).
static bool LayoutOk(const Layout& L, int n) {
    if (L.count < 1 || L.count > n) {
        return false;
    }
    for (int i = 0; i < L.count; i++) {
        const Slot& s = L.slots[i];
        if (s[0] < 0 || s[1] < 0 || s[0] + s[2] > 1896 || s[1] + s[3] > 1014) {
            return false;
        }
        if (L.count > 1 && (s[2] - 12 < 500 || s[3] - 12 < 300)) {
            return false;
        }
        for (int j = i + 1; j < L.count; j++) {
            if (Overlap(s, L.slots[j])) {
                return false;
            }
        }
    }
    return true;
}

static Layout GetL(std::vector<double> w,
                   std::vector<int> needW = {},
                   std::vector<int> needH = {},
                   unsigned seed = 0,
                   std::wstring avoid = L"",
                   std::vector<int> comfortW = {}) {
    LayoutRequest r;
    r.w = w;
    r.needW = needW;
    r.needH = needH;
    r.x = 0;
    r.y = 0;
    r.width = 1896;
    r.height = 1014;
    r.gap = 12;
    r.minW = 500;
    r.minH = 300;
    r.comfortW = comfortW;
    r.seed = seed;
    r.avoid = avoid;
    return GetBestLayout(r);
}

static double Area(const Slot& s) {
    return (double)s[2] * s[3];
}

static void TestSettings() {
    auto s = LoadSettings();
    CHECK(s->tileHotkey == L"Ctrl+Alt+W", "tile hotkey default");
    CHECK(s->restoreHotkey == L"Ctrl+Alt+R", "restore hotkey default");
    CHECK(s->gap == 12 && s->minWidth == 500 && s->minHeight == 300,
          "sizes default");
    CHECK(s->weights[L"code"] == 5, "Code weight 5");
    CHECK(s->weights[L"discord"] == 2.5, "Discord weight 2.5");
    CHECK(s->weights[L"nvidia app"] == 1, "NVIDIA App weight 1");
    CHECK(s->weights.count(L"javaw") && s->weights[L"javaw"] == 0,
          "javaw weight 0");
    CHECK(Contains(s->wideApps, L"chrome"), "chrome is a wide app");
    CHECK(s->mainScreenApps.empty(), "no main screen apps by default");
    CHECK(Contains(s->gameFolders, L"\\steamapps\\"), "steamapps game folder");

    UINT mods;
    UINT vk;
    CHECK(ParseHotkey(L"Ctrl+Alt+W", &mods, &vk) && vk == 'W' &&
              mods == (MOD_CONTROL | MOD_ALT | MOD_NOREPEAT),
          "parse Ctrl+Alt+W");
    CHECK(ParseHotkey(L"win + shift + f12", &mods, &vk) && vk == VK_F12 &&
              mods == (MOD_WIN | MOD_SHIFT | MOD_NOREPEAT),
          "parse win + shift + f12");
    CHECK(!ParseHotkey(L"Ctrl+Alt", &mods, &vk), "no key is an error");
    CHECK(!ParseHotkey(L"Ctrl+F25", &mods, &vk), "F25 is an error");
    CHECK(!ParseHotkey(L"Ctrl+Space", &mods, &vk), "unknown key is an error");
    CHECK(!ParseHotkey(L"W", &mods, &vk), "a letter alone is an error");
    CHECK(!ParseHotkey(L"7", &mods, &vk), "a digit alone is an error");
    CHECK(ParseHotkey(L"F9", &mods, &vk) && vk == VK_F9,
          "an F-key alone is fine");
    CHECK(ParseHotkey(L"Shift+1", &mods, &vk) && vk == '1', "Shift+1 is fine");
}

// The layout cases of Test.ps1.
static void TestLayout() {
    for (auto c : std::vector<std::vector<double>>{{5},
                                                   {5, 4, 4},
                                                   {2.5, 2, 2, 1.5},
                                                   {1, 1, 1, 1, 1, 1},
                                                   {3, 3, 3, 3},
                                                   {2, 1}}) {
        CHECK(LayoutOk(GetL(c), (int)c.size()), "basic layouts are readable");
    }
    Layout L = GetL({5, 4, 4});
    CHECK(L.count == 3, "3 main apps should all fit");
    CHECK(Area(L.slots[0]) > Area(L.slots[1]),
          "most important app should get the most area");
    L = GetL(std::vector<double>(12, 1));
    CHECK(LayoutOk(L, 12) && L.count <= 9, "12 apps can't all be readable");
    L = GetL({2.5, 2, 2}, {952, 0, 0});
    CHECK(LayoutOk(L, 3) && L.slots[0][2] >= 952,
          "Discord's minimum width respected");
    L = GetL({2, 2}, {1200, 1200});
    CHECK(L.count == 2 && L.slots[0][0] == L.slots[1][0],
          "two wide apps should stack");
    L = GetL({2, 2}, {1200, 1200}, {800, 800});
    CHECK(L.count == 1, "two big apps (1200x800) cannot share one screen");
    L = GetL({2, 2}, {}, {800, 800});
    CHECK(L.count == 2 && L.slots[0][1] == L.slots[1][1],
          "two tall apps should go side by side");
    L = GetL({5, 5, 4}, {0, 0, 614}, {}, 0, L"", {800, 1280, 800});
    CHECK(LayoutOk(L, 3) && L.slots[1][2] >= 1000,
          "a wide app should get a wide slot");
    L = GetL({2.5, 2, 2, 1.5}, {814, 812, 0, 0}, {0, 612, 0, 0});
    CHECK(LayoutOk(L, 4) && L.count >= 3,
          "Discord, Spotify and one more should fit");
    L = GetL({5, 5, 4.5}, {0, 0, 614});
    CHECK(!(L.slots[0][0] == L.slots[1][0] && L.slots[1][0] == L.slots[2][0]),
          "three flat full-width rows should lose against a mix");

    std::map<std::wstring, int> seen;
    for (unsigned s = 1; s <= 30; s++) {
        L = GetL({5, 4.5, 2.5}, {}, {}, s);
        CHECK(LayoutOk(L, 3), "random layouts are readable");
        seen[L.sig] = 1;
    }
    CHECK(seen.size() >= 3, "random layouts should vary");
    Layout a = GetL({5, 4.5}, {}, {}, 7);
    Layout b = GetL({5, 4.5}, {}, {}, 7, a.sig);
    CHECK(a.sig != b.sig, "random layout should not repeat the last one");
    for (unsigned s = 0; s <= 40; s++) {
        L = GetL({5, 4.5, 2.5, 2}, {}, {}, s);
        for (int i = 0; i < L.count; i++) {
            CHECK(!(L.slots[i][2] >= 1896 && L.slots[i][3] * 2 < 1014),
                  "no full-width tile less than half the screen tall");
        }
    }
    for (unsigned s = 1; s <= 20; s++) {
        L = GetL({5, 2}, {}, {}, s);
        CHECK(L.slots[0][1] == L.slots[1][1],
              "two apps should always be side by side");
    }

    auto item = [](double w, bool solo = false) {
        Item it;
        it.w = w;
        it.solo = solo;
        return it;
    };
    std::vector<Item> it = {item(3), item(3), item(2), item(1), item(1)};
    auto g = GetMonitorGroups(it, 2);
    CHECK(g[0].size() == 2 && g[1].size() == 3,
          "main monitor should get only weight-3 apps");
    g = GetMonitorGroups({item(1), item(1)}, 2);
    CHECK(g[0].size() == 1, "main monitor gets the top app when none is 3");
    auto solo = it;
    solo.push_back(item(2, true));
    g = GetMonitorGroups(solo, 2);
    CHECK(g[0].size() == 1 && g[0][0].solo && g[1].size() == 5,
          "a main screen app should get the main monitor alone");
    g = GetMonitorGroups(it, 1);
    CHECK(g[0].size() == 5, "single monitor should get everything");

    // Many apps must not take forever (the splits double with each app).
    DWORD start = GetTickCount();
    L = GetL(std::vector<double>(30, 1), {}, {}, 5);
    CHECK(LayoutOk(L, 30), "30 apps: readable layout");
    DWORD ms = GetTickCount() - start;
    HarnessLog(L"30 apps took %u ms", ms);
    CHECK(ms < 3000, "30 apps should take less than 3 seconds");
}

// Learned weights: stored usage, suggestions, accepted weights.
static void TestUsage() {
    CHECK(!LoadSettings()->learnWeights, "Learn weights is opt-in (off)");
    g_testSettings[L"learnWeights"] = L"1";
    Usage u;
    u.time[L"code"] = 4 * 3600;
    u.time[L"discord"] = 2 * 3600;
    u.time[L"spotify"] = 0.5 * 3600;
    u.time[L"javaw"] = 3600;
    u.switches[L"chrome|code"] = 12;
    Usage back;
    CHECK(AddUsage(UsageText(1234, u), &back) == 1234 &&
              back.time == u.time && back.switches == u.switches,
          "usage survives storing");
    CHECK(UsageText(1234, u).find(L'\n') == std::wstring::npos &&
              UsageText(1234, u).find(kRecordEnd) != std::wstring::npos,
          "stored values have no line breaks (portable Windhawk's INI file)");
    CHECK(AddUsage(L"", &back) == -1 && AddUsage(L"junk", &back) == -1,
          "empty or broken usage is no day");
    Usage own;
    CHECK(AddUsage(L"day\t7\ntime\twindhawk\t50\ntime\twindhawk-mod\t9\n"
                   L"time\tcode\t3\nswitch\tcode|windhawk\t2\n",
                   &own) == 7 &&
              own.time.size() == 1 && own.time[L"code"] == 3 &&
              own.switches.empty(),
          "Windhawk's own processes are not counted as used apps");

    auto weights = LoadSettings()->weights;
    Usage little;
    little.time[L"code"] = 3600;
    CHECK(SuggestWeights(little, weights).empty(),
          "no suggestions before 5 active hours");
    auto list = SuggestWeights(u, weights);
    // code 5 -> 5, discord 2.5 -> 1 + 4 * sqrt(0.5) = 3.8 -> 4, spotify
    // 2 -> 2.4 -> 2.5 (too small a change), javaw has weight 0.
    CHECK(list.size() == 1 && list[0].app == L"discord" &&
              list[0].old == 2.5 && list[0].suggested == 4,
          "suggests discord 4, nothing else");

    CHECK(UserValueName(L"usage3").starts_with(L"S-1-") &&
              UserValueName(L"usage3").ends_with(L"_usage3"),
          "per-user values carry the user's SID");
    g_values[L"learnedWeights"] = NumbersText({{L"discord", 4}});
    CHECK(LoadSettings()->weights[L"discord"] == 2.5,
          "another account's (unprefixed) accepted weight doesn't count");
    g_values[UserValueName(L"learnedWeights")] = NumbersText({{L"discord", 4}});
    CHECK(LoadSettings()->weights[L"discord"] == 4,
          "an accepted weight wins over the list");
    g_testSettings[L"learnWeights"] = L"0";
    CHECK(LoadSettings()->weights[L"discord"] == 2.5,
          "Learn weights off: only the list counts");

    // Expired day slots are deleted when read, recent ones kept.
    int today = Today();
    Usage one;
    one.time[L"code"] = 60;
    std::wstring old = UsageValueName(today - kUsageDays);
    g_values[UsageValueName(today - 1)] = UsageText(today - 1, one);
    g_values[old] = UsageText(today - kUsageDays, one);
    CHECK(LoadRecentUsage().time[L"code"] == 60 &&
              g_values.contains(UsageValueName(today - 1)) &&
              (old == UsageValueName(today) || !g_values.contains(old)),
          "usage older than 14 days is deleted, recent days kept");
    g_usageToday.time[L"code"] = 2;
    g_usageDirty = true;
    ForgetUsage();
    bool none = !g_usageDirty && g_usageToday.time.empty();
    for (int i = 0; i < kUsageDays; i++) {
        none = none && !g_values.contains(UsageValueName(i));
    }
    CHECK(none, "turning Learn weights off deletes the usage record");
    g_testSettings[L"learnWeights"] = L"0";
    g_values.clear();
}

// Pairs: settings, monitor groups, side by side, suggestions.
static void TestPairs() {
    g_testSettings[L"pairs[0]"] = L"Code + Spotify";
    g_testSettings[L"pairs[1]"] = L"code, discord";
    g_testSettings[L"pairs[2]"] = L"lonely";
    auto s = LoadSettings();
    CHECK(s->partners[L"code"] == L"spotify" &&
              s->partners[L"spotify"] == L"code" &&
              !s->partners.contains(L"discord") &&
              !s->partners.contains(L"lonely"),
          "pairs: first pair wins, one app alone is skipped");
    g_testSettings[L"learnWeights"] = L"1";
    g_values[UserValueName(L"learnedPairs")] = L"chrome\tslack\n";
    CHECK(LoadSettings()->partners[L"slack"] == L"chrome",
          "accepted pair suggestions count (also stored by 2.0 with \\n)");
    g_values[UserValueName(L"learnedPairs")] =
        std::wstring(L"chrome\tslack") + kRecordEnd + L"steam\tdiscord";
    CHECK(LoadSettings()->partners[L"discord"] == L"steam",
          "records split at the record separator");
    g_testSettings[L"learnWeights"] = L"0";
    g_values.clear();
    g_testSettings.erase(L"pairs[0]");
    g_testSettings.erase(L"pairs[1]");
    g_testSettings.erase(L"pairs[2]");

    auto item = [](int id, double w, const wchar_t* name) {
        Item it;
        it.hwnd = (HWND)(INT_PTR)id;
        it.w = w;
        it.name = name;
        return it;
    };
    // Spotify (2) would go to the second monitor; paired with Code (5) it
    // joins Code on the main monitor, right after it.
    std::vector<Item> items = {item(1, 5, L"code"), item(2, 4, L"claude"),
                               item(3, 2.5, L"discord"),
                               item(4, 2, L"spotify")};
    LinkPairs(items, {{L"code", L"spotify"}, {L"spotify", L"code"}});
    CHECK(items[0].partner == items[3].hwnd && items[3].partner == items[0].hwnd,
          "pair linked");
    auto g = GetMonitorGroups(items, 2);
    CHECK(g[0].size() == 3 && g[0][0].name == L"code" &&
              g[0][1].name == L"spotify" && g[1].size() == 1,
          "a pair goes to the monitor of its more important app, together");

    // Apps 1 and 2 of four often end up bottom left and top right (not
    // touching); as a pair they must share an edge, with all four shown.
    int apart = 0;
    for (auto w : std::vector<std::vector<double>>{
             {5, 4, 4, 2}, {5, 4.5, 2.5, 2}, {3, 3, 3, 3}}) {
        LayoutRequest r;
        r.w = w;
        r.width = 1896;
        r.height = 1014;
        r.gap = 12;
        r.minW = 500;
        r.minH = 300;
        for (unsigned seed = 0; seed <= 20; seed++) {
            r.seed = seed;
            r.pairs.clear();
            Layout free = GetBestLayout(r);
            apart += !Touch(free.slots[1], free.slots[2]);
            r.pairs = {{1, 2}};
            Layout L = GetBestLayout(r);
            CHECK(LayoutOk(L, 4) && L.count == free.count &&
                      Touch(L.slots[1], L.slots[2]),
                  "paired apps share an edge, no app less shown");
        }
    }
    CHECK(apart > 0, "the pair case is a real one");

    Usage u;
    u.time[L"code"] = 6 * 3600;
    u.switches[L"chrome|code"] = 80;
    u.switches[L"code|discord"] = 60;
    u.switches[L"discord|spotify"] = 55;
    u.switches[L"slack|zoom"] = 20;
    u.switches[L"javaw|steam"] = 90;
    auto list = SuggestPairs(u, *LoadSettings());
    CHECK(list.size() == 2 && list[0].first == L"chrome" &&
              list[0].second == L"code" && list[1].first == L"discord" &&
              list[1].second == L"spotify",
          "pair suggestions: most switches, each app once, no weight 0");
    u.time[L"code"] = 3600;
    CHECK(SuggestPairs(u, *LoadSettings()).empty(),
          "no pair suggestions before 5 active hours");
}

// The preview shows exactly what the release applies (first pass, same seed),
// in the preview window's coordinates (a second monitor at x 1920).
static void TestPreview() {
    MonitorPlan mp;
    mp.work = {1920, 0, 3840, 1032};
    mp.half = 6;
    for (int i = 0; i < 12; i++) {
        Item it;
        it.hwnd = (HWND)(INT_PTR)(i + 1);
        it.w = i < 2 ? 5 : 1;
        it.name = L"app" + std::to_wstring(i);
        mp.items.push_back(it);
    }
    LayoutRequest& r = mp.req;
    r.x = 1926;
    r.y = 6;
    r.width = 1908;
    r.height = 1020;
    r.gap = 12;
    r.minW = 500;
    r.minH = 300;
    r.seed = 42;
    SetApps(r, mp.items, 1);
    PreviewData p = GetPreview(mp);

    LayoutRequest again = mp.req;
    SetApps(again, mp.items, 1);
    Layout L = GetBestLayout(again);
    bool same = (int)p.tiles.size() == L.count;
    for (int i = 0; same && i < L.count; i++) {
        const Slot& s = L.slots[i];
        RECT want = {s[0] + 6 - 1920, s[1] + 6, s[0] + s[2] - 6 - 1920,
                     s[1] + s[3] - 6};
        same = EqualRect(&p.tiles[i].rect, &want) &&
               p.tiles[i].label == mp.items[i].name;
    }
    CHECK(same, "preview tiles = the slots the release applies");
    CHECK(L.count < 12 && p.minimized.starts_with(
                              L"app" + std::to_wstring(L.count)),
          "preview lists the apps that will be minimized");
}

// Learned minimum sizes: stored at 100%, only grow, survive storing, scale up
// again on a scaled monitor, don't creep when reloaded.
static void TestMinSizes() {
    MinSizes m;
    CHECK(GrowMinSize(m, L"discord", 900, 500, 1.5) && m[L"discord"][0] == 600,
          "min size stored at 100%");
    CHECK(!GrowMinSize(m, L"discord", 800, 400, 1.5),
          "a smaller minimum changes nothing");
    CHECK(GrowMinSize(m, L"discord", 1000, 100, 1.0) &&
              m[L"discord"][0] == 1000 && m[L"discord"][1] == 500 / 1.5,
          "min size only grows");
    MinSizes back = ParseMinSizes(MinSizesText(m));
    int w = (int)std::ceil(back[L"discord"][0] * 1.5);
    int h = (int)std::ceil(back[L"discord"][1] * 1.5);
    CHECK(back.size() == 1 && w == 1500 && h == 500,
          "min size survives storing and scales to the monitor");
    CHECK(!GrowMinSize(back, L"discord", w, h, 1.5),
          "reloaded min size does not creep");
    CHECK(ParseMinSizes(L"").empty(), "no stored min sizes");
}

// Dock memory: monitor set keys, stored layouts, matching windows to them.
static void TestDock() {
    RECT a = {0, 0, 1920, 1080};
    RECT b = {-2560, -200, 0, 1240};
    std::wstring key = MonitorSetKey({a, b});
    CHECK(key == MonitorSetKey({b, a}) &&
              key == L"-2560,-200,0,1240;0,0,1920,1080",
          "monitor set key: sorted bounds, any order");
    CHECK(LayoutValueName(key) == LayoutValueName(MonitorSetKey({b, a})) &&
              LayoutValueName(key) != LayoutValueName(MonitorSetKey({a})) &&
              LayoutValueName(key) == UserValueName(LayoutValueName(key).substr(
                                           LayoutValueName(key).size() - 14)),
          "one stored value per monitor set");

    std::vector<SavedWindow> saved = {{L"code", {-2554, -194, -6, 1234}, false},
                                      {L"chrome", {6, 6, 954, 1068}, false},
                                      {L"chrome", {966, 6, 1914, 1068}, false},
                                      {L"spotify", {0, 0, 0, 0}, true}};
    auto back = ParseSavedLayout(SavedLayoutText(key, saved), key);
    bool same = back.size() == saved.size();
    for (size_t i = 0; same && i < saved.size(); i++) {
        same = back[i].name == saved[i].name &&
               EqualRect(&back[i].rect, &saved[i].rect) &&
               back[i].minimized == saved[i].minimized;
    }
    CHECK(same, "saved layout survives storing");
    CHECK(ParseSavedLayout(SavedLayoutText(key, saved), L"0,0,1920,1080")
              .empty(),
          "a layout of another monitor set is not used");
    CHECK(ParseSavedLayout(L"", key).empty(), "no saved layout");

    auto match =
        MatchSaved({L"chrome", L"discord", L"chrome", L"chrome", L"code"},
                   saved);
    CHECK((match == std::vector<int>{1, -1, 2, -1, 0}),
          "windows take the saved places of their app in order");
}

// Screen-share guard: settings and how capture records are read.
static void TestShareGuard() {
    auto s = LoadSettings();
    CHECK(Contains(s->streamApps, L"discord") &&
              Contains(s->streamApps, L"msteams") &&
              Contains(s->privateApps, L"whatsapp.root") &&
              Contains(s->privateApps, L"olk"),
          "stream and private app defaults");
    CHECK(AppNameFromPath(L"C:\\Apps\\Discord.EXE") == L"discord" &&
              AppNameFromPath(L"obs64.exe") == L"obs64",
          "app name from a path");
    CHECK(ConsentAppName(
              L"C:#Users#x#AppData#Local#Discord#app-1.0.9259#Discord.exe",
              false) == L"discord",
          "desktop app capture record");
    CHECK(ConsentAppName(L"MSTeams_8wekyb3d8bbwe", true) == L"msteams" &&
              ConsentAppName(L"Microsoft.ScreenSketch_8wekyb3d8bbwe", true) ==
                  L"screensketch",
          "store app capture record");
    CHECK(CaptureInUse(134377003994927053, 0) &&
              !CaptureInUse(134377003994927053, 134377004321140178) &&
              !CaptureInUse(0, 0),
          "capturing = started and not stopped since");
    CHECK(!HeldByGuard(*s, L"whatsapp"), "not sharing: nothing held");
    g_sharingApp = L"discord";
    CHECK(HeldByGuard(*s, L"whatsapp") && !HeldByGuard(*s, L"code"),
          "while sharing, private apps are left out of tiling and undo");
    g_sharingApp.clear();
    // Reads this user's real records (read only): must not crash.
    HarnessLog(L"sharing now: \"%ls\"", GetSharingApp(*s).c_str());
}

// ---- live test with real windows and hotkeys ----
static void PressHotkey(WORD key) {
    INPUT in[6] = {};
    WORD keys[3] = {VK_CONTROL, VK_MENU, key};
    for (int i = 0; i < 3; i++) {
        in[i].type = INPUT_KEYBOARD;
        in[i].ki.wVk = keys[i];
        in[5 - i].type = INPUT_KEYBOARD;
        in[5 - i].ki.wVk = keys[i];
        in[5 - i].ki.dwFlags = KEYEVENTF_KEYUP;
    }
    UINT sent = SendInput(6, in, sizeof(INPUT));
    HarnessLog(L"SendInput sent %u of 6", sent);
}

static void SaveScreenshot(const wchar_t* file) {
    int x = GetSystemMetrics(SM_XVIRTUALSCREEN);
    int y = GetSystemMetrics(SM_YVIRTUALSCREEN);
    int w = GetSystemMetrics(SM_CXVIRTUALSCREEN);
    int h = GetSystemMetrics(SM_CYVIRTUALSCREEN);
    HDC screen = GetDC(nullptr);
    HDC mem = CreateCompatibleDC(screen);
    HBITMAP bmp = CreateCompatibleBitmap(screen, w, h);
    HGDIOBJ old = SelectObject(mem, bmp);
    BitBlt(mem, 0, 0, w, h, screen, x, y, SRCCOPY);
    SelectObject(mem, old);
    BITMAPINFOHEADER bi{sizeof(bi), w, -h, 1, 24, BI_RGB};
    int stride = (w * 3 + 3) & ~3;
    std::vector<BYTE> pixels((size_t)stride * h);
    GetDIBits(mem, bmp, 0, h, pixels.data(), (BITMAPINFO*)&bi, DIB_RGB_COLORS);
    BITMAPFILEHEADER bf{0x4D42};
    bf.bfOffBits = sizeof(bf) + sizeof(bi);
    bf.bfSize = bf.bfOffBits + (DWORD)pixels.size();
    std::ofstream out(file, std::ios::binary);
    out.write((char*)&bf, sizeof(bf));
    out.write((char*)&bi, sizeof(bi));
    out.write((char*)pixels.data(), pixels.size());
    DeleteObject(bmp);
    DeleteDC(mem);
    ReleaseDC(nullptr, screen);
}

static std::vector<HWND> NotepadWindows() {
    std::vector<HWND> result;
    for (HWND hwnd : GetAppWindows()) {
        WCHAR cls[64];
        GetClassName(hwnd, cls, 64);
        if (wcscmp(cls, L"Notepad") == 0) {
            result.push_back(hwnd);
        }
    }
    return result;
}

static void PrintWindows(const wchar_t* what) {
    HarnessLog(L"--- %s ---", what);
    for (HWND hwnd : GetAppWindows()) {
        RECT r = GetVisibleRect(hwnd);
        WCHAR cls[64];
        GetClassName(hwnd, cls, 64);
        HarnessLog(L"%-28s x=%5d y=%5d w=%5d h=%5d max=%d min=%d", cls, r.left,
                   r.top, r.right - r.left, r.bottom - r.top, IsZoomed(hwnd),
                   IsIconic(hwnd));
    }
}

struct Before {
    bool zoomed;
    bool iconic;
    RECT rect;
};

static bool Near(const RECT& a, const RECT& b) {
    return abs(a.left - b.left) <= 2 && abs(a.top - b.top) <= 2 &&
           abs(a.right - b.right) <= 2 && abs(a.bottom - b.bottom) <= 2;
}

static void TestLive() {
    for (int i = 0; i < 3; i++) {
        ShellExecute(nullptr, L"open", L"notepad.exe", nullptr, nullptr,
                     SW_SHOWNORMAL);
    }
    Sleep(3000);
    std::vector<HWND> notepads = NotepadWindows();
    CHECK(notepads.size() >= 3, "3 Notepad windows open");
    if (notepads.size() < 3) {
        return;
    }
    // One maximized, one minimized, one normal: the restore hotkey must bring
    // back each state.
    ShowWindow(notepads[0], SW_MAXIMIZE);
    ShowWindow(notepads[2], SW_MINIMIZE);
    Sleep(1000);
    std::map<HWND, Before> before;
    for (HWND hwnd : GetAppWindows()) {
        before[hwnd] = {!!IsZoomed(hwnd), !!IsIconic(hwnd),
                        GetVisibleRect(hwnd)};
    }
    HWND fg = GetForegroundWindow();
    PrintWindows(L"before");
    SaveScreenshot(L"screenshots\\mod-1-before.bmp");

    // Like Windhawk: init on this thread, hotkeys on the mod's own thread.
    CHECK(WhTool_ModInit(), "WhTool_ModInit");

    PressHotkey('W');
    Sleep(2000);
    PrintWindows(L"after Ctrl+Alt+W");
    SaveScreenshot(L"screenshots\\mod-2-tiled.bmp");
    std::vector<RECT> shown;
    for (HWND hwnd : NotepadWindows()) {
        if (!IsIconic(hwnd)) {
            CHECK(!IsZoomed(hwnd), "tiled window is not maximized");
            shown.push_back(GetVisibleRect(hwnd));
        }
    }
    CHECK(shown.size() >= 2, "at least 2 Notepad windows tiled");
    for (size_t i = 0; i < shown.size(); i++) {
        for (size_t j = i + 1; j < shown.size(); j++) {
            RECT a = shown[i];
            RECT b = shown[j];
            CHECK(!(a.left < b.right - 2 && b.left < a.right - 2 &&
                    a.top < b.bottom - 2 && b.top < a.bottom - 2),
                  "tiled windows don't overlap");
        }
    }
    CHECK(GetForegroundWindow() == fg, "tiling keeps the focus");

    // A second press (another layout) must not overwrite the saved state.
    PressHotkey('W');
    Sleep(1500);
    // An app "closed to the tray" (like Discord) only hides its window: the
    // restore hotkey must not bring it back.
    HWND trayed = notepads[1];
    ShowWindow(trayed, SW_HIDE);
    Sleep(500);
    PressHotkey('R');
    Sleep(2500);
    PrintWindows(L"after Ctrl+Alt+R");
    SaveScreenshot(L"screenshots\\mod-3-restored.bmp");
    CHECK(!IsWindowVisible(trayed), "restore keeps a hidden window hidden");
    for (const auto& [hwnd, b] : before) {
        if (!IsWindow(hwnd) || hwnd == trayed) {
            continue;
        }
        CHECK(!!IsZoomed(hwnd) == b.zoomed && !!IsIconic(hwnd) == b.iconic,
              "window back in its old state (normal, maximized, minimized)");
        if (!b.zoomed && !b.iconic) {
            CHECK(Near(GetVisibleRect(hwnd), b.rect),
                  "window back at its old position");
        }
    }
    CHECK(GetForegroundWindow() == fg, "restoring keeps the focus");
    CHECK(g_undo.empty(), "undo state cleared");

    // A changed hotkey takes effect without restarting.
    g_testSettings[L"tileHotkey"] = L"Ctrl+Alt+T";
    WhTool_ModSettingsChanged();
    Sleep(500);
    PressHotkey('T');
    Sleep(2000);
    PrintWindows(L"after Ctrl+Alt+T (changed hotkey)");
    int tiled = 0;
    for (HWND hwnd : NotepadWindows()) {
        tiled += !IsZoomed(hwnd) && !IsIconic(hwnd);
    }
    CHECK(tiled >= 2, "changed hotkey tiles");

    WhTool_ModUninit();
    CHECK(g_thread == nullptr, "hotkey thread stopped");
    for (HWND hwnd : NotepadWindows()) {
        PostMessage(hwnd, WM_CLOSE, 0, 0);
    }
}

int wmain(int argc, wchar_t** argv) {
    if (argc < 3) {
        HarnessLog(L"usage: harness settings.txt layout|live");
        return 2;
    }
    std::wifstream in(argv[1]);
    std::wstring line;
    while (std::getline(in, line)) {
        size_t tab = line.find(L'\t');
        if (tab != std::wstring::npos) {
            g_testSettings[line.substr(0, tab)] = line.substr(tab + 1);
        }
    }
    HarnessLog(L"%zu settings read", g_testSettings.size());
    // Like the tool process Windhawk starts (its manifest declares this).
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);

    if (wcscmp(argv[2], L"layout") == 0) {
        TestSettings();
        TestLayout();
        TestUsage();
        TestPairs();
        TestPreview();
        TestMinSizes();
        TestDock();
        TestShareGuard();
    } else {
        CreateDirectory(L"screenshots", nullptr);
        TestLive();
    }
    if (g_failures) {
        HarnessLog(L"%d check(s) failed", g_failures);
        return 1;
    }
    HarnessLog(L"all checks ok");
    return 0;
}
