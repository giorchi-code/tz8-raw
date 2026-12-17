// Shared by the command line tool and the Windows/Linux window: finding .TZR files and UTF-8 file names.
#pragma once
#include <algorithm>
#include <filesystem>
#include <string>
#include <vector>
namespace fs = std::filesystem;

inline fs::path from_utf8(const std::string &s) { return fs::u8path(s); }
inline std::string to_utf8(const fs::path &p) { auto u = p.u8string(); return std::string(u.begin(), u.end()); }

inline bool is_tzr(const fs::path &p) {
    std::string n = to_utf8(p.filename()), e = to_utf8(p.extension());
    std::transform(e.begin(), e.end(), e.begin(), [](unsigned char c) { return (char)std::tolower(c); });
    return e == ".tzr" && n.rfind("._", 0) != 0;        // "._": hidden macOS files
}

// .TZR files from a file or a folder, subfolders included
inline std::vector<std::string> find_tzr(const std::string &item) {
    std::vector<std::string> v; std::error_code ec; fs::path p = from_utf8(item);
    if (fs::is_directory(p, ec)) {
        fs::recursive_directory_iterator it(p, fs::directory_options::skip_permission_denied, ec), end;
        while (!ec && it != end) {
            std::error_code e2;
            if (it->is_regular_file(e2) && is_tzr(it->path())) v.push_back(to_utf8(it->path()));
            it.increment(ec);
        }
        std::sort(v.begin(), v.end());
    } else if (fs::is_regular_file(p, ec) && is_tzr(p)) v.push_back(item);
    return v;
}

inline std::string dng_name(const std::string &tzr, const std::string &folder) {
    fs::path p = from_utf8(tzr), q = p.stem(); q += ".DNG";
    return to_utf8((folder.empty() ? p.parent_path() : from_utf8(folder)) / q);
}
