// UmaMenu - menu F9 para virar uma Umamusume no RDR2 (ScriptHookRDR2)
#include <windows.h>
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>
#include <atomic>
#include <cstring>
#ifndef min
#define min(a, b) ((a) < (b) ? (a) : (b))
#define max(a, b) ((a) > (b) ? (a) : (b))
#endif

typedef DWORD Hash; typedef int Ped;
typedef void (*KeyboardHandler)(DWORD, WORD, BYTE, BOOL, BOOL, BOOL, BOOL);
#ifdef _MSC_VER
__declspec(dllimport) void scriptWait(DWORD);
__declspec(dllimport) void scriptRegister(HMODULE, void (*)());
__declspec(dllimport) void scriptUnregister(HMODULE);
__declspec(dllimport) void keyboardHandlerRegister(KeyboardHandler);
__declspec(dllimport) void keyboardHandlerUnregister(KeyboardHandler);
__declspec(dllimport) void nativeInit(UINT64);
__declspec(dllimport) void nativePush64(UINT64);
__declspec(dllimport) PUINT64 nativeCall();
__declspec(dllimport) PUINT64 getGlobalPtr(int);
#else                                                   // zig/clang no Linux (build.sh): nomes do MSVC
void scriptWait(DWORD) __asm__("?scriptWait@@YAXK@Z");
void scriptRegister(HMODULE, void (*)()) __asm__("?scriptRegister@@YAXPEAUHINSTANCE__@@P6AXXZ@Z");
void scriptUnregister(HMODULE) __asm__("?scriptUnregister@@YAXPEAUHINSTANCE__@@@Z");
void keyboardHandlerRegister(KeyboardHandler) __asm__("?keyboardHandlerRegister@@YAXP6AXKGEHHHH@Z@Z");
void keyboardHandlerUnregister(KeyboardHandler) __asm__("?keyboardHandlerUnregister@@YAXP6AXKGEHHHH@Z@Z");
void nativeInit(UINT64) __asm__("?nativeInit@@YAX_K@Z");
void nativePush64(UINT64) __asm__("?nativePush64@@YAX_K@Z");
PUINT64 nativeCall() __asm__("?nativeCall@@YAPEA_KXZ");
PUINT64 getGlobalPtr(int) __asm__("?getGlobalPtr@@YAPEA_KH@Z");
#endif

template <typename T> void push(T v) { UINT64 x = 0; static_assert(sizeof(T) <= 8, ""); memcpy(&x, &v, sizeof(T)); nativePush64(x); }
template <typename R, typename... A> R call(UINT64 h, A... a) { nativeInit(h); (push(a), ...); return *reinterpret_cast<R*>(nativeCall()); }
template <typename... A> void run(UINT64 h, A... a) { nativeInit(h); (push(a), ...); nativeCall(); }
struct Vec3 { float x; DWORD _0; float y; DWORD _1; float z; DWORD _2; };

static Hash joaat(const char* s) {
    Hash h = 0;
    for (; *s; ++s) { h += (BYTE)tolower((BYTE)*s); h += h << 10; h ^= h >> 6; }
    h += h << 3; h ^= h >> 11; h += h << 15; return h;
}

static Ped  playerPed()  { return call<Ped>(0x096275889B8E0EE0); }
static int  playerId()   { return call<int>(0x217E9DC48139933D); }
static Hash modelOf(Ped p) { return call<Hash>(0xDA76A9F39210D365, p); }

struct Uma { std::string name; Hash model; };
static std::vector<Uma> umas;
static HMODULE self;
static std::wstring ini;                                // caminho em Unicode: no Wine a pasta pode ter acentos
static int   menuKey = VK_F9;
static float runSpeed = 7.5f, sprintSpeed = 15.0f, accel = 10.0f;
static bool  speedOn = true, strideOn = true, staminaOn = false;
static float strideBase = 7.0f, strideMax = 2.2f;   // m/s da animacao normal; ritmo maximo

static std::atomic<int> pressed{0};
static std::atomic<bool> hookWorks{false};               // o ScriptHook esta entregando teclas?
static std::atomic<ULONGLONG> polledAt{0};
static void onKey(DWORD key, WORD, BYTE, BOOL, BOOL, BOOL wasDown, BOOL isUp) {
    hookWorks = true;
    if (isUp || GetTickCount64() - polledAt < 1000) return;   // esta mesma tecla ja foi lida pela reserva
    if (wasDown && key != VK_UP && key != VK_DOWN) return;
    pressed = (int)key;
}
// Reserva (Wine/Proton): se o ScriptHook nunca entregar teclas, le o teclado direto.
static void pollKeys() {
    static bool down[5]; static int wait = 0; static ULONGLONG due = 0;
    if (hookWorks) return;
    const int keys[5] = {menuKey, VK_UP, VK_DOWN, VK_RETURN, VK_BACK};
    DWORD pid = 0; GetWindowThreadProcessId(GetForegroundWindow(), &pid);
    bool focus = pid == GetCurrentProcessId(); ULONGLONG t = GetTickCount64();
    for (int i = 0; i < 5; i++) {
        bool d = focus && (GetAsyncKeyState(keys[i]) & 0x8000);
        if (d && !down[i]) { wait = keys[i]; due = t + 100; }  // da tempo de o ScriptHook responder primeiro
        down[i] = d;
    }
    if (wait && t >= due) { polledAt = t; pressed = wait; wait = 0; }
}

static float iniF(const wchar_t* k, float d) {
    wchar_t b[64]; GetPrivateProfileStringW(L"Velocidade", k, L"", b, 64, ini.c_str());
    float v; return swscanf_s(b, L"%f", &v) == 1 && std::isfinite(v) && v >= 0 ? v : d;
}
static void loadIni() {
    static wchar_t p[4096]; GetModuleFileNameW(self, p, 4096);
    ini = p; ini = ini.substr(0, ini.find_last_of(L"\\/") + 1) + L"UmaMenu.ini";
    menuKey = GetPrivateProfileIntW(L"Menu", L"Tecla", VK_F9, ini.c_str());
    speedOn = GetPrivateProfileIntW(L"Velocidade", L"Ativada", 1, ini.c_str()) != 0;
    runSpeed = min(iniF(L"Correndo", runSpeed), 40.0f); sprintSpeed = min(iniF(L"Disparada", sprintSpeed), 40.0f);
    staminaOn = GetPrivateProfileIntW(L"Estamina", L"Infinita", 0, ini.c_str()) != 0;
    strideOn = GetPrivateProfileIntW(L"Velocidade", L"PassadaRapida", 1, ini.c_str()) != 0;
    strideBase = max(iniF(L"PassadaBase", strideBase), 2.0f); strideMax = min(max(iniF(L"PassadaMaxima", strideMax), 1.0f), 4.0f);
    accel = max(iniF(L"Aceleracao", accel), 0.5f);
    static wchar_t w[16384]; static char b[65536]; umas.clear();
    DWORD n = GetPrivateProfileSectionW(L"Personagens", w, 16384, ini.c_str());
    memset(b, 0, sizeof b); if (n) WideCharToMultiByte(CP_UTF8, 0, w, (int)n, b, sizeof b - 2, nullptr, nullptr);
    for (char* s = b; *s; s += strlen(s) + 1) {
        char* e = strchr(s, '='); if (!e || *s == ';') continue;
        std::string n(s, e - s), m(e + 1);
        while (!m.empty() && (m.back() == ' ' || m.back() == '\r')) m.pop_back();
        while (!n.empty() && n.back() == ' ') n.pop_back();
        while (!m.empty() && m.front() == ' ') m.erase(0, 1);
        umas.push_back({n, joaat(m.c_str())});
    }
}

static void rect(float x, float y, float w, float h, int r, int g, int b, int a) { run(0x405224591DF02025, x, y, w, h, r, g, b, a, 0, 0); }
static void text(const char* s, float x, float y, float sc, int r, int g, int b) {
    run(0xA1253A3C870B6843, sc, sc);
    run(0x16FA5CE47F184F1E, r, g, b, 255);
    const char* v = call<const char*>(0xFA925AC00EB830B9, 10, "LITERAL_STRING", s);
    run(0x16794E044C9EFB58, v, x, y);
}

static void logf(const std::string& s) {
    static bool first = true; std::wstring p = ini.substr(0, ini.size() - 3) + L"log"; FILE* f = nullptr;
    if (_wfopen_s(&f, p.c_str(), first ? L"w" : L"a") || !f) return;
    first = false; fprintf(f, "%s\n", s.c_str()); fclose(f);
}
static std::string msg; static ULONGLONG msgUntil = 0;
static void notify(const std::string& s) { msg = s; msgUntil = GetTickCount64() + 4000; }

static bool isUma(Hash h) { for (auto& u : umas) if (u.model == h) return true; return false; }
static Hash original = 0;
static Ped backup = 0;                                   // copia escondida do original, com a roupa que ele usava

static bool exists(Ped p) { return p && call<BOOL>(0xD42BD6EB2E0F1677, p); }
static void dropBackup() {
    if (exists(backup)) { Ped h = backup; run(0xCC0EF140F99365C5, &h); }
    backup = 0;
}
static void saveOriginal(Ped p) {
    dropBackup();
    backup = call<Ped>(0xEF29A16337FACADB, p, FALSE, FALSE, TRUE);
    if (!exists(backup)) { backup = 0; logf("nao consegui guardar a roupa original"); return; }
    run(0xDC19C288082E586E, backup, TRUE, TRUE);
    run(0x1794B4FCC84D812F, backup, FALSE);
    run(0xF66F820909453B8C, backup, FALSE, FALSE);
    run(0x7D9EFB7AD6B19754, backup, TRUE);
    run(0xA5C38736C426FCB8, backup, TRUE);
    run(0x9F8AA94D6D97DBF4, backup, TRUE);
    Vec3 c = call<Vec3>(0xA86D5F069399F44D, p, TRUE, TRUE);   // debaixo do chao: nunca aparece no lugar do jogador
    run(0x239A3351AC1DA385, backup, c.x, c.y, c.z - 40.0f, FALSE, FALSE, FALSE);
}

// ---------- passada: animacao de corrida no ritmo da velocidade (acaba com os pes deslizando)
struct Clip { const char* dict; const char* name; };
static const Clip clips[] = { {"mech_loco_m@character@arthur@normal@unarmed@sprint", "move"},
                              {"mech_loco_m@character@jack@normal@unarmed@sprint", "move"},
                              {"mech_loco@player@zero@generic@base", "sprint"} };
static const Clip* clip = nullptr; static bool clipTried = false, striding = false; static Ped stridePed = 0;
static void loadClip() {                                 // nao bloqueia: pede e confere nos quadros seguintes
    static int i = 0; static ULONGLONG until = 0;
    if (clip || clipTried) return;
    if (i >= 3) { clipTried = true; logf("nenhuma animacao de corrida disponivel"); return; }
    if (!until) {
        if (!call<BOOL>(0x537F44CB0D7F150D, clips[i].dict)) { i++; return; }
        run(0xA862A2AD321F94B4, clips[i].dict); until = GetTickCount64() + 5000;
    }
    if (call<BOOL>(0x27FF6FE8009B40CA, clips[i].dict)) { clip = &clips[i]; logf(std::string("animacao: ") + clip->dict); }
    else if (GetTickCount64() > until) { until = 0; i++; }
}
static void stopStride() {
    if (striding && clip && exists(stridePed)) run(0x97FF36A1D40EA00A, stridePed, clip->dict, clip->name, -4.0f);
    striding = false;
}
static void stride(Ped p, float speed) {
    static ULONGLONG retry = 0; static int fails = 0;
    bool busy = call<BOOL>(0x936F967D4BE1CE9D, playerId()) || call<BOOL>(0x34616828CD07F1A1, p) || call<BOOL>(0x24B100C68C645951, p) || call<BOOL>(0x4E209B2C1EAD5159, p);
    float rate = speed / strideBase;
    if (!strideOn || busy || fails >= 5 || rate < (striding ? 1.05f : 1.15f)) { stopStride(); return; }
    loadClip(); if (!clip) return;
    ULONGLONG t = GetTickCount64();
    if (striding && stridePed == p && call<BOOL>(0xDEE49D5CA6C49148, p, clip->dict, clip->name, 3)) {
        fails = 0; run(0xEAA885BA3CEA4E4A, p, clip->dict, clip->name, min(rate, strideMax)); return;
    }
    if (t < retry) return;
    if (striding) fails++;                               // a animacao nao pegou: tenta poucas vezes e desiste
    retry = t + 600; striding = true; stridePed = p;
    // LOOPING | SECONDARY | DONT_SUPPRESS_LOCO: o jogador continua no controle
    run(0xEA47FE3719165B94, p, clip->dict, clip->name, 4.0f, -4.0f, -1, 1 | 16 | 65536, 0.0f, FALSE, 0, FALSE, (const char*)nullptr, FALSE);
    if (fails == 5) logf("a animacao de corrida nao iniciou; passada rapida suspensa");
}
static void logBones(Ped p) {
    static const char* const n[] = {"MH_Dress_L_BackLook00", "MH_Dress_R_BackLook00", "MH_Dress_L_FrontLook00", "MH_Dress_L_SideLook00", "MH_Dress_L_BackLook01", "MH_Dress_L_BackLook02"};
    static const int id[] = {21630, 11606, 46922, 45792, 21631, 21632};
    for (int i = 0; i < 6; i++) logf(std::string("osso ") + n[i] + " = " + std::to_string(call<int>(0x3F428D08BE5AAE31, p, id[i])));
}

// O script medium_update do jogo (1491.50) devolve o modelo que estiver em Global_1935630.f_2; com 0 ele aceita qualquer um.
// Global_40.f_39 vai para o save: nunca recebe uma Uma, sempre fica com o protagonista.
static const int gWanted = 1935630 + 2, gSaved = 40 + 39;
static Hash hero = 0;                                    // protagonista guardado enquanto o jogo esta "segurado"
static bool isHero(Hash h) { return h == joaat("player_zero") || h == joaat("player_three"); }
static Hash getG(int i) { PUINT64 g = getGlobalPtr(i); return g ? (Hash)*g : 0; }
static void setG(int i, Hash h) { PUINT64 g = getGlobalPtr(i); if (g) *(Hash*)g = h; }
static bool hold() {
    if (hero) return true;
    Hash w = getG(gWanted), s = getG(gSaved);
    if (!isHero(w) || w != s) return false;              // outra versao do jogo, ou troca em andamento: nao mexe
    hero = w; setG(gWanted, 0); return true;
}
static void letGo() {
    if (!hero) return;
    if (!getG(gWanted)) setG(gWanted, hero);
    if (!getG(gSaved)) setG(gSaved, hero);
    hero = 0;
}
static bool inMission() { return call<BOOL>(0xB15CD1CF58771DE1) != 0; }

static std::string hex(Hash h) { char b[16]; snprintf(b, sizeof b, "0x%08X", (unsigned)h); return b; }
static bool ready(Ped p) { return call<BOOL>(0xA0BC8FAED8CFEB3C, p) != 0; }
static void logState(const char* when) {
    Ped p = playerPed();
    logf(std::string(when) + ": ped " + std::to_string(p) + ", modelo " + hex(modelOf(p)) + (isUma(modelOf(p)) ? " (uma)" : " (NAO e uma)") + ", pronto " + (ready(p) ? "sim" : "NAO") + ", copia " + (exists(backup) ? "sim" : "nao") + ", globais " + hex(getG(gWanted)) + "/" + hex(getG(gSaved)));
}
static bool become(Hash model, bool uma) {
    if (!call<BOOL>(0xD6F3B6D7716CFF8E, model) || !call<BOOL>(0x392C8D8E07B70EFC, model)) { notify("Modelo nao encontrado (confira a pasta lml)"); return false; }
    run(0xFA28FE3A6246FC30, model, FALSE);
    for (ULONGLONG t = GetTickCount64() + 10000; !call<BOOL>(0x1283B8B89DD5D1B6, model);) {
        if (GetTickCount64() > t) { run(0x4AD96EF928BD4F9A, model); notify("O modelo demorou demais para carregar"); return false; }
        text("Carregando...", 0.03f, 0.08f, 0.45f, 255, 255, 255);
        scriptWait(0);
    }
    if (uma && !hold()) {
        logf("globais inesperadas: " + hex(getG(gWanted)) + "/" + hex(getG(gSaved)) + "; troca cancelada");
        run(0x4AD96EF928BD4F9A, model); notify("O jogo nao esta pronto para a troca (veja UmaMenu.log)"); return false;
    }
    Hash now = modelOf(playerPed());
    stopStride();
    if (uma && !isUma(now)) { original = now; saveOriginal(playerPed()); }
    logState("antes da troca");
    run(0xED40380076A31506, playerId(), model, FALSE);
    scriptWait(0);
    for (ULONGLONG t = GetTickCount64() + 3000; modelOf(playerPed()) != model && GetTickCount64() < t;) scriptWait(0);
    Ped p = playerPed();
    if (modelOf(p) != model) {                           // nao diz que virou se nao virou
        logState("TROCA RECUSADA"); run(0x4AD96EF928BD4F9A, model);
        if (uma && !isUma(modelOf(p))) { dropBackup(); original = 0; letGo(); }
        notify("O jogo recusou a troca de modelo"); return false;
    }
    if (uma) {                                           // aplica a roupa unica do modelo e espera as pecas carregarem
        for (int i = 0; i < 3; i++) {
            run(0x283978A15512B2FE, p, TRUE);
            run(0xCC8CA3E88256E58F, p, FALSE, TRUE, TRUE, TRUE, FALSE);
            scriptWait(100);
            for (ULONGLONG t = GetTickCount64() + 2000; !ready(p) && GetTickCount64() < t;) scriptWait(0);
            p = playerPed(); if (ready(p) || modelOf(p) != model) break;
        }
    }
    else {
        run(0x77FF8D35EEC6BBC4, p, 0, FALSE);
        if (exists(backup) && modelOf(backup) == model) { run(0xCC8CA3E88256E58F, p, FALSE, TRUE, TRUE, TRUE, FALSE); scriptWait(50); p = playerPed(); run(0xE952D6431689AD9A, backup, p); }
    }
    run(0xCC8CA3E88256E58F, p, FALSE, TRUE, TRUE, TRUE, FALSE);
    run(0x1794B4FCC84D812F, p, TRUE);
    if (uma) logBones(p); else { scriptWait(200); dropBackup(); p = playerPed(); }
    run(0xAC2767ED8BDFAB15, p, call<int>(0x15D757606D170C3C, p, FALSE), 0);
    run(0x4AD96EF928BD4F9A, model);
    logState("depois da troca");
    return true;
}

// Enquanto for Uma, segura o script do jogo; em morte, missao ou troca de protagonista, devolve o controle a ele.
static Hash want = 0; static ULONGLONG wantAt = 0; static int retries = 0, reported = 0; static bool goBack = false;
static bool canSwap(Ped p) {
    return !call<BOOL>(0x7D5B1F88E7504BBA, p) && call<BOOL>(0x7964097FCE4C244B, playerId()) && !call<BOOL>(0x460BC76A0E10655E, p) && !call<BOOL>(0x997ABD671D25CA0B, p, TRUE);
}
static void choose(Hash h) { want = h; wantAt = GetTickCount64(); retries = reported = 0; goBack = false; }
static void guard(Ped p) {
    static ULONGLONG lostAt = 0; ULONGLONG t = GetTickCount64(), age = t - wantAt;
    if (goBack && exists(p) && canSwap(p)) {             // missao comecou: volta ao original com a roupa guardada
        goBack = false;
        if (isUma(modelOf(p)) && original && become(original, false)) original = 0;
        return;
    }
    if (!want) return;
    if (hero && getG(gWanted)) { logState("o jogo definiu o protagonista"); want = 0; hero = 0; lostAt = 0; original = 0; dropBackup(); return; }
    if (hero && getG(gSaved) != hero) setG(gSaved, hero);   // protege o save
    if (!exists(p)) return;
    if (call<BOOL>(0x7D5B1F88E7504BBA, p)) { logState("morreu"); want = 0; lostAt = 0; letGo(); original = 0; dropBackup(); return; }
    if (inMission()) { logState("missao comecou"); want = 0; lostAt = 0; letGo(); goBack = true; notify("Missao: voltando ao personagem original"); return; }
    static const int marks[] = {1, 5, 15, 30};
    if (reported < 4 && age >= marks[reported] * 1000ULL) { logState((std::to_string(marks[reported]) + " s depois").c_str()); reported++; }
    if (modelOf(p) == want) { lostAt = 0; return; }
    if (!lostAt) { lostAt = t; logState("O JOGO DESFEZ A TROCA"); }
    if (age > 30000 || retries >= 3) {
        if (age <= 30000) notify("O jogo insiste em voltar ao personagem original (veja UmaMenu.log)");
        want = 0; lostAt = 0; letGo(); if (modelOf(p) == original) { original = 0; dropBackup(); }
        return;
    }
    if (t - lostAt < 500 || !canSwap(p)) return;
    retries++; lostAt = 0; logf("trocando de novo, tentativa " + std::to_string(retries)); become(want, true);
}

static float cur = 0; static ULONGLONG lastTick = 0;
static void updateSpeed(Ped p) {
    ULONGLONG t = GetTickCount64(); float dt = min((t - lastTick) / 1000.0f, 0.1f); lastTick = t;
    bool sprint = call<BOOL>(0x57E457CD2C0FC168, p) != 0, running = sprint || call<BOOL>(0xC5286FFC176F28A2, p);
    bool ok = speedOn && running && isUma(modelOf(p)) && !call<BOOL>(0x7D5B1F88E7504BBA, p)
        && call<BOOL>(0x01FEE67DB37F59B2, p) && !call<BOOL>(0x460BC76A0E10655E, p) && !call<BOOL>(0x997ABD671D25CA0B, p, TRUE)
        && !call<BOOL>(0xFB92A102F1C4DFA3, p) && !call<BOOL>(0xCEDABC5900A0BF97, p) && !call<BOOL>(0x53E8CB4F48BFE623, p)
        && !call<BOOL>(0x59643424B68D52B5, p) && !call<BOOL>(0x9DE327631295B4C2, p) && !call<BOOL>(0x47E4E977581C5B55, p);
    if (!ok) { cur = 0; stopStride(); return; }
    Vec3 v = call<Vec3>(0x4805D2B1D8CF94A9, p, 0), f = call<Vec3>(0x2412D9C05BB09B97, p);
    float real = std::sqrt(v.x * v.x + v.y * v.y), len = std::sqrt(f.x * f.x + f.y * f.y);
    if (len < 0.01f) return;
    run(0x085BF80FA50A39D1, p, 1.15f);                   // animacao mais rapida (limite do jogo)
    float target = sprint ? sprintSpeed : runSpeed;
    if (cur < real || cur <= 0) cur = real;
    if (real < cur * 0.5f) cur = real;                   // bateu em algo: nao empurra contra a parede
    cur = cur < target ? min(cur + accel * dt, target) : max(cur - 2 * accel * dt, target);
    stride(p, cur);
    if (cur > real) run(0x1C99BB7B6E96D16F, p, f.x / len * cur, f.y / len * cur, v.z);
}

static void updateStamina(Ped p) {                       // barra e nucleo sempre cheios
    if (!staminaOn || !exists(p) || call<BOOL>(0x7D5B1F88E7504BBA, p)) return;
    run(0xC3D4B754C0E86B9E, p, 1000.0f);
    if (call<int>(0x36731AC041289BB1, p, 1) < 100) run(0xC6258F41D86676E0, p, 1, 100);
}

static void drawMenu(int sel, Hash now) {
    const float x = 0.03f, w = 0.24f, top = 0.12f, row = 0.036f; int n = (int)umas.size() + 4;
    float h = 0.06f + n * row + 0.04f;
    rect(x + w / 2, top + h / 2, w, h, 12, 12, 16, 215);
    rect(x + w / 2, top + 0.025f, w, 0.05f, 214, 84, 140, 235);
    text("UMAMUSUME", x + 0.012f, top + 0.008f, 0.50f, 255, 255, 255);
    for (int i = 0; i < n; i++) {
        float y = top + 0.06f + i * row; bool s = i == sel;
        if (s) rect(x + w / 2, y + row / 2 - 0.002f, w - 0.008f, row - 0.004f, 255, 214, 230, 235);
        std::string t = i < (int)umas.size() ? umas[i].name : i == n - 4 ? std::string("Velocidade extra: ") + (speedOn ? "LIGADA" : "DESLIGADA") : i == n - 3 ? std::string("Passada rapida: ") + (strideOn ? "LIGADA" : "DESLIGADA") : i == n - 2 ? std::string("Estamina infinita: ") + (staminaOn ? "LIGADA" : "DESLIGADA") : "Voltar ao personagem original";
        if (i < (int)umas.size() && umas[i].model == now) t += "  (atual)";
        int c = s ? 25 : 240; text(t.c_str(), x + 0.014f, y + 0.003f, 0.34f, c, c, c);
    }
    text("Setas: escolher   Enter: confirmar   Backspace: fechar", x + 0.012f, top + h - 0.032f, 0.24f, 190, 190, 190);
}

static void logEnv() {                                  // diz no log o que esta faltando, sem precisar adivinhar
    typedef const char* (*WineVer)(); HMODULE nt = GetModuleHandleW(L"ntdll.dll");
    WineVer wv = nt ? (WineVer)GetProcAddress(nt, "wine_get_version") : nullptr;
    logf(std::string("UmaMenu v6 - ") + (wv ? std::string("Wine ") + wv() : std::string("Windows")));
    logf("personagens no ini: " + std::to_string(umas.size()));
    logf(std::string("Lenny's Mod Loader (vfs.asi): ") + (GetModuleHandleW(L"vfs.asi") ? "carregado" : "NAO carregado"));
    int bad = 0;
    for (auto& u : umas) { bool ok = call<BOOL>(0xD6F3B6D7716CFF8E, u.model) != 0; bad += !ok; logf("  " + u.name + ": " + (ok ? "modelo encontrado" : "MODELO NAO ENCONTRADO")); }
    if (bad == (int)umas.size() && bad) logf(wv ? "nenhum modelo: o LML nao funcionou neste prefixo (rode UmaMenu_linux.sh)" : "nenhum modelo: o LML nao funcionou");
}

static void scriptMain() {
    loadIni(); bool logged = false; const ULONGLONG born = GetTickCount64(); bool open = false; int sel = 0; pressed = 0;
    for (;;) {
        pollKeys(); int k = pressed.exchange(0), n = (int)umas.size() + 4;
        if (k == menuKey) open = !open;
        else if (open && k == VK_UP) sel = (sel + n - 1) % n;
        else if (open && k == VK_DOWN) sel = (sel + 1) % n;
        else if (open && k == VK_BACK) open = false;
        else if (open && k == VK_RETURN) {
            Ped p = playerPed();
            if (sel == n - 4) speedOn = !speedOn;
            else if (sel == n - 3) strideOn = !strideOn;
            else if (sel == n - 2) staminaOn = !staminaOn;
            else if (call<BOOL>(0x7D5B1F88E7504BBA, p) || !call<BOOL>(0x7964097FCE4C244B, playerId())) notify("Agora nao da: espere recuperar o controle");
            else if (call<BOOL>(0x460BC76A0E10655E, p) || call<BOOL>(0x997ABD671D25CA0B, p, TRUE)) notify("Desmonte antes de trocar de personagem");
            else if (sel == n - 1) { if (!original) notify("Voce ja esta no personagem original"); else if (become(original, false)) { want = 0; letGo(); original = 0; open = false; } }
            else if (inMission()) notify("Termine a missao antes de trocar");
            else if (become(umas[sel].model, true)) { choose(umas[sel].model); notify("Voce virou " + umas[sel].name + "!"); open = false; }
        }
        Ped p = playerPed();
        if (!logged && exists(p) && GetTickCount64() - born > 5000) { logged = true; logEnv(); }   // espera o jogo carregar
        guard(p); p = playerPed();
        updateSpeed(p);
        updateStamina(p);
        if (open && !call<BOOL>(0x535384D6067BA42E)) drawMenu(sel, modelOf(p));
        if (GetTickCount64() < msgUntil) text(msg.c_str(), 0.03f, 0.08f, 0.40f, 255, 214, 230);
        scriptWait(0);
    }
}

BOOL APIENTRY DllMain(HMODULE h, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) { self = h; scriptRegister(h, scriptMain); keyboardHandlerRegister(onKey); }
    else if (reason == DLL_PROCESS_DETACH) { scriptUnregister(h); keyboardHandlerUnregister(onKey); }
    return TRUE;
}
