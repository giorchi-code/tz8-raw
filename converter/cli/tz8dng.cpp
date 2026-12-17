// tz8dng: Lumix TZ8 .TZR files to DNG, from the command line.
#include "../core/tz8core.h"
#include "common.hpp"
#include <cstdio>
#include <set>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <shellapi.h>
#endif

static int usage(FILE *f) {
    fprintf(f, "TZ8 Converter %s: Lumix DMC-TZ8 .TZR raw files to DNG\n\n"
        "usage: tz8dng [options] file.TZR | folder ...\n\n"
        "  -o FOLDER          where to write the DNG files (default: next to each .TZR)\n"
        "  --lossless         lossless compression (default; about half the size, same pixels)\n"
        "  --uncompressed     no compression (larger files, for programs that cannot read lossless DNG)\n"
        "  --jpeg FILE        JPEG to copy the metadata from (one .TZR only; default: the one with the same name)\n"
        "  --no-repair        leave shifted columns, missing rows and defective pixels as they are\n"
        "  --no-overwrite     skip .TZR files that already have their DNG\n"
        "  --version, --help\n\n"
        "If the JPEG is missing the DNG is still created, without metadata, and the file counts as an error.\n"
        "Exit code: 0 all fine (warnings included), 1 at least one error, 2 wrong command.\n\n"
        "This product includes DNG technology under license by Adobe.\n", tz8_version());
    return f == stderr ? 2 : 0;
}

static int run(const std::vector<std::string> &a) {
    std::vector<std::string> files; std::string dest, jpeg; int flags = TZ8_REPAIR | TZ8_LOSSLESS; bool overwrite = true; int missing = 0;
    for (size_t i = 0; i < a.size(); i++) {
        const std::string &x = a[i];
        if (x == "-h" || x == "--help") return usage(stdout);
        if (x == "--version") { printf("%s\n", tz8_version()); return 0; }
        if (x == "--no-repair") flags &= ~TZ8_REPAIR;
        else if (x == "--lossless") flags |= TZ8_LOSSLESS;
        else if (x == "--uncompressed") flags &= ~TZ8_LOSSLESS;
        else if (x == "--no-overwrite") overwrite = false;
        else if (x == "-o" || x == "--jpeg") { if (++i >= a.size()) return usage(stderr); (x == "-o" ? dest : jpeg) = a[i]; }
        else if (x.size() > 1 && x[0] == '-') { fprintf(stderr, "unknown option: %s\n\n", x.c_str()); return usage(stderr); }
        else { auto v = find_tzr(x); if (v.empty()) { fprintf(stderr, "no .TZR file: %s\n", x.c_str()); missing++; } files.insert(files.end(), v.begin(), v.end()); }
    }
    if (files.empty()) return missing ? 1 : usage(stderr);
    if (!jpeg.empty() && files.size() != 1) { fprintf(stderr, "--jpeg works with one .TZR only\n"); return 2; }
    if (!dest.empty()) { std::error_code ec; fs::create_directories(from_utf8(dest), ec); }
    int done = 0, warned = 0, nojpeg = 0, errors = 0, skipped = 0; std::set<std::string> used;
    for (auto &t : files) {
        std::string d = dng_name(t, dest); std::error_code ec;
        if (!used.insert(d).second) { printf("%s\nERROR: another file already gave %s: skipped\n", t.c_str(), d.c_str()); errors++; continue; }
        if (!overwrite && fs::exists(from_utf8(d), ec)) { printf("%s: the DNG already exists, skipped\n", t.c_str()); skipped++; continue; }
        std::vector<char> m(8192);
        int r = tz8_convert(t.c_str(), jpeg.empty() ? nullptr : jpeg.c_str(), d.c_str(), flags, m.data(), (int)m.size());
        std::string s(m.data()); while (!s.empty() && s.back() == '\n') s.pop_back();
        if (r == TZ8_ERROR) { printf("%s\nERROR: %s\n", t.c_str(), s.c_str()); errors++; }
        else { printf("%s\n", s.c_str()); done++; if (r == TZ8_WARNING) warned++; if (r == TZ8_NO_JPEG) nojpeg++; }
        fflush(stdout);
    }
    printf("\n%d DNG created, %d with warnings, %d without metadata (JPEG problem), %d not converted, %d skipped\n", done, warned, nojpeg, errors, skipped);
    return nojpeg || errors || missing ? 1 : 0;
}

int main(int argc, char **argv) {
    std::vector<std::string> a;
#ifdef _WIN32
    SetConsoleOutputCP(CP_UTF8); (void)argc; (void)argv;
    int n = 0; wchar_t **w = CommandLineToArgvW(GetCommandLineW(), &n);
    for (int i = 1; w && i < n; i++) a.push_back(to_utf8(fs::path(w[i])));
#else
    for (int i = 1; i < argc; i++) a.push_back(argv[i]);
#endif
    return run(a);
}
