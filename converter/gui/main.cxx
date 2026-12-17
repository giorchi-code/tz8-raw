// TZ8 Converter for Windows and Linux (FLTK 1.4): same window and same choices as the Mac app.
// This product includes DNG technology under license by Adobe.
#include "../cli/common.hpp"
#include "../core/tz8core.h"
#include <FL/Fl.H>
#include <FL/Fl_Box.H>
#include <FL/Fl_Button.H>
#include <FL/Fl_Check_Button.H>
#include <FL/Fl_Choice.H>
#include <FL/Fl_Double_Window.H>
#include <FL/Fl_Hold_Browser.H>
#include <FL/Fl_Multiline_Output.H>
#include <FL/Fl_Native_File_Chooser.H>
#include <FL/Fl_PNG_Image.H>
#include <FL/Fl_Progress.H>
#include <FL/Fl_Return_Button.H>
#include <FL/Fl_Round_Button.H>
#include <FL/filename.H>
#include <FL/fl_ask.H>
#include <atomic>
#include <memory>
#include <set>
#include <sstream>
#include <thread>

enum State { Waiting, Working, Ok, Warning, Error, NoJpeg, Skipped };
struct Item { std::string tzr, text = "waiting", details, dng; State state = Waiting; };

static std::vector<Item> items;                 // touched by the window thread only
static std::string folder;
static std::atomic<bool> busy{false};
static std::thread worker;
static Fl_Hold_Browser *list; static Fl_Multiline_Output *details;
static Fl_Button *b_files, *b_folder, *b_clear, *b_choose, *b_open, *b_convert;
static Fl_Round_Button *r_next, *r_other; static Fl_Check_Button *c_overwrite, *c_repair; static Fl_Choice *ch_compression;
static Fl_Box *path_box, *summary; static Fl_Progress *bar;

static std::string name(const std::string &p) { return to_utf8(from_utf8(p).filename()); }
static void tell(const std::string &s) { summary->copy_label(s.c_str()); }

static std::string line(const Item &v) {
    static const char *sign[] = {"-", "...", "OK", "!", "X", "X", "!"};
    static const int col[] = {16, 16, FL_DARK_GREEN, 84, FL_RED, FL_RED, 84};
    std::string c = "@C" + std::to_string(col[v.state]) + "@.";
    return c + sign[v.state] + "\t@." + name(v.tzr) + "\t" + (v.state == Ok ? "@." : c) + v.text;
}
static void show_details() {
    int i = list->value(); details->value(i > 0 && i <= (int)items.size() ? items[i - 1].details.c_str() : "");
}
static void update() {
    bool idle = !busy, dng = false; for (auto &v : items) dng |= !v.dng.empty();
    auto on = [](Fl_Widget *w, bool x) { x ? w->activate() : w->deactivate(); };
    on(b_convert, idle && !items.empty()); on(b_clear, idle && !items.empty()); on(b_open, idle && dng);
    for (Fl_Widget *w : {(Fl_Widget *)b_files, (Fl_Widget *)b_folder, (Fl_Widget *)b_choose, (Fl_Widget *)r_next, (Fl_Widget *)r_other,
                         (Fl_Widget *)c_overwrite, (Fl_Widget *)c_repair, (Fl_Widget *)ch_compression}) on(w, idle);
}
static void add_paths(const std::vector<std::string> &paths) {
    if (busy) { tell("Wait until the conversion is over, then add more files."); return; }
    std::set<std::string> seen; for (auto &v : items) seen.insert(v.tzr);
    size_t before = items.size();
    for (auto &p : paths) for (auto &t : find_tzr(p)) if (seen.insert(t).second) {
        Item v; v.tzr = v.details = t; items.push_back(v); list->add(line(v).c_str()); }
    tell(items.size() == before ? "No new .TZR file in the selection." : std::to_string(items.size()) + " files in the list.");
    update();
}

// dropped text: one path per line, on Linux as file:// with special characters as %XX
static std::vector<std::string> from_drop(const char *t) {
    std::vector<std::string> v; std::istringstream s(t ? t : ""); std::string r;
    while (std::getline(s, r)) {
        while (!r.empty() && (r.back() == '\r' || r.back() == '\0')) r.pop_back();
        if (r.rfind("file://", 0) == 0) {
            std::string u = r.substr(7), o; if (!u.empty() && u[0] != '/') u = u.substr(std::min(u.find('/'), u.size()));
            for (size_t i = 0; i < u.size(); i++) {
                if (u[i] == '%' && i + 2 < u.size() && isxdigit((unsigned char)u[i + 1]) && isxdigit((unsigned char)u[i + 2])) {
                    o += (char)std::stoi(u.substr(i + 1, 2), nullptr, 16); i += 2; } else o += u[i]; }
            r = o;
        }
        if (!r.empty()) v.push_back(r);
    }
    return v;
}
static void choose_files(Fl_Widget *, void *) {
    Fl_Native_File_Chooser c(Fl_Native_File_Chooser::BROWSE_MULTI_FILE); c.title("Choose the .TZR files"); c.filter("TZ8 raw files\t*.{TZR,tzr}");
    if (c.show() == 0) { std::vector<std::string> v; for (int i = 0; i < c.count(); i++) v.push_back(c.filename(i)); add_paths(v); }
}
static void choose_tzr_folder(Fl_Widget *, void *) {
    Fl_Native_File_Chooser c(Fl_Native_File_Chooser::BROWSE_DIRECTORY); c.title("Folder with the .TZR files (DCIM works too)"); if (c.show() == 0) add_paths({c.filename()});
}
static void destination(Fl_Widget *w, void *) {
    if (w == b_choose || (w == r_other && folder.empty())) {
        Fl_Native_File_Chooser c(Fl_Native_File_Chooser::BROWSE_SAVE_DIRECTORY); c.title("Folder for the DNG files");
        if (c.show() == 0) { folder = c.filename(); path_box->copy_label(folder.c_str()); w = r_other; } else if (w == b_choose) return;
    }
    bool other = w == r_other && !folder.empty(); r_other->value(other); r_next->value(!other);
}
static void clear(Fl_Widget *, void *) { items.clear(); list->clear(); details->value(""); bar->value(0); tell("List empty."); update(); }
static void open_folder(Fl_Widget *, void *) {
    for (auto &v : items) if (!v.dng.empty()) {
        std::string d = to_utf8(fs::absolute(from_utf8(v.dng)).parent_path()); char m[512] = "";
#ifdef _WIN32
        if (!fl_open_uri(("file:///" + d).c_str(), m, sizeof m)) fl_alert("Cannot open %s\n%s", d.c_str(), m);
#else
        if (!fl_open_uri(("file://" + d).c_str(), m, sizeof m)) fl_alert("Cannot open %s\n%s", d.c_str(), m);
#endif
        return; }
}

struct Result { size_t i; Item v; bool done; };
static void arrive(void *p) {                                   // in the window thread
    std::unique_ptr<Result> e((Result *)p); if (e->i >= items.size()) return;
    items[e->i] = e->v; list->text((int)e->i + 1, line(e->v).c_str());
    if (e->done) bar->value(bar->value() + 1);
    if (list->value() == (int)e->i + 1) show_details();
}
static void finished(void *p) {
    std::unique_ptr<std::string> s((std::string *)p); busy = false; if (worker.joinable()) worker.join(); tell(*s); update();
}
static void send(Fl_Awake_Handler f, void *p) { while (Fl::awake(f, p) != 0) std::this_thread::sleep_for(std::chrono::milliseconds(5)); }

static void convert(Fl_Widget *, void *) {
    if (busy || items.empty()) return;
    std::vector<std::pair<size_t, Item>> jobs;
    for (size_t i = 0; i < items.size(); i++) if (items[i].state == Waiting) jobs.push_back({i, items[i]});
    if (jobs.empty()) for (size_t i = 0; i < items.size(); i++) jobs.push_back({i, items[i]});
    std::string dest = r_other->value() ? folder : ""; bool overwrite = c_overwrite->value();
    int flags = (c_repair->value() ? TZ8_REPAIR : 0) | (ch_compression->value() == 1 ? TZ8_LOSSLESS : 0);
    busy = true; bar->maximum((float)jobs.size()); bar->value(0); tell("Converting\xE2\x80\xA6"); update();
    worker = std::thread([=]() {
        int count[7] = {0}; std::set<std::string> used; std::vector<char> m(8192);
        for (auto &l : jobs) {
            Item v = l.second; v.state = Working; v.text = "converting"; send(arrive, new Result{l.first, v, false});
            std::string d = dng_name(v.tzr, dest); std::error_code ec; v.dng.clear(); v.details = d;
            if (!used.insert(d).second) { v.state = Error; v.text = "another file has the same name: save next to the .TZR files"; }
            else if (!overwrite && fs::exists(from_utf8(d), ec)) { v.state = Skipped; v.text = "skipped: the DNG already exists"; v.dng = d; }
            else {
                m[0] = 0; int r = tz8_convert(v.tzr.c_str(), nullptr, d.c_str(), flags, m.data(), (int)m.size());
                std::string t = m.data(), x, warn, err, last = "error"; std::istringstream s(t);
                while (std::getline(s, x)) { if (x.empty()) continue; last = x;
                    if (warn.empty() && x.rfind("WARNING: ", 0) == 0) warn = x.substr(9);
                    if (x.rfind("ERROR: ", 0) == 0) err = x.substr(7); }
                v.details = t + "DNG: " + d;
                if (r == TZ8_ERROR) { v.state = Error; v.text = last; }
                else { v.dng = d; v.state = r == TZ8_NO_JPEG ? NoJpeg : r == TZ8_WARNING ? Warning : Ok;
                       v.text = v.state == Ok ? name(d) : v.state == Warning ? warn : err; }
            }
            count[v.state]++; send(arrive, new Result{l.first, v, true});
        }
        std::ostringstream o; o << "Done: " << count[Ok] + count[Warning] + count[NoJpeg] << " converted";
        if (count[NoJpeg]) o << ", " << count[NoJpeg] << " without metadata because the JPEG is missing";
        if (count[Warning]) o << ", " << count[Warning] << " with warnings";
        if (count[Error]) o << ", " << count[Error] << " not converted";
        if (count[Skipped]) o << ", " << count[Skipped] << " skipped";
        o << ". Select a file for the details."; send(finished, new std::string(o.str()));
    });
}

// box at the top: click it or drop files on it (the rest of the window accepts files too)
struct Window : Fl_Double_Window {
    using Fl_Double_Window::Fl_Double_Window; Fl_Box *zone = nullptr;
    void light(bool on) { zone->color(on ? fl_rgb_color(205, 226, 255) : fl_rgb_color(240, 243, 247)); zone->redraw(); }
    int handle(int e) override {
        switch (e) {
            case FL_DND_ENTER: case FL_DND_DRAG: light(true); return 1;
            case FL_DND_RELEASE: return 1;
            case FL_DND_LEAVE: light(false); return 1;
            case FL_PASTE: light(false); add_paths(from_drop(Fl::event_text())); return 1;
            case FL_PUSH: if (Fl::event_inside(zone) && !busy) { choose_tzr_folder(nullptr, nullptr); return 1; } break;
            default: break;
        }
        return Fl_Double_Window::handle(e);
    }
};
static void close_window(Fl_Widget *w, void *) { if (busy) tell("Conversion in progress: wait until it is over before closing."); else w->hide(); }

int main(int argc, char **argv) {
    const int L = 740, A = 640, M = 14, W = L - 2 * M; int rest = 1;
    Fl::lock(); Fl::scheme("gtk+"); Fl::background(240, 240, 242); Fl::set_color(16, 105, 105, 110); Fl::set_font(FL_HELVETICA, Fl::get_font(FL_HELVETICA)); FL_NORMAL_SIZE = 13;
    Fl::args(argc, argv, rest, [](int, char **, int &) { return 0; });
    auto *f = new Window(L, A, "TZ8 Converter");
    f->zone = new Fl_Box(FL_FLAT_BOX, M, M, W, 78, "Drop .TZR files or the DCIM folder here\nor click to choose a folder. Keep the JPEG files next to the .TZR files.");
    f->zone->labelsize(14); f->light(false); f->zone->box(FL_BORDER_BOX);
    static int columns[] = {34, 124, 0};
    list = new Fl_Hold_Browser(M, 102, W, 226); list->column_widths(columns); list->column_char('\t'); list->callback([](Fl_Widget *, void *) { show_details(); });
    details = new Fl_Multiline_Output(M, 336, W, 96); details->textfont(FL_COURIER); details->textsize(11); details->wrap(1);
    b_files = new Fl_Button(M, 442, 130, 28, "Add files..."); b_files->callback(choose_files);
    b_folder = new Fl_Button(M + 138, 442, 150, 28, "Add folder..."); b_folder->callback(choose_tzr_folder);
    b_clear = new Fl_Button(M + 296, 442, 120, 28, "Clear list"); b_clear->callback(clear);
    r_next = new Fl_Round_Button(M, 478, 320, 24, "Save each DNG next to its .TZR"); r_next->value(1); r_next->callback(destination);
    r_other = new Fl_Round_Button(M, 504, 160, 24, "Save all DNG files in:"); r_other->callback(destination);
    path_box = new Fl_Box(M + 164, 504, W - 164 - 98, 24, "no folder chosen"); path_box->align(FL_ALIGN_LEFT | FL_ALIGN_INSIDE | FL_ALIGN_CLIP);
    b_choose = new Fl_Button(L - M - 90, 502, 90, 28, "Choose..."); b_choose->callback(destination);
    c_overwrite = new Fl_Check_Button(M, 534, 220, 24, "Overwrite existing DNG files"); c_overwrite->value(1);
    c_repair = new Fl_Check_Button(M + 240, 534, 400, 24, "Fix shifted columns, missing rows and defective pixels"); c_repair->value(1);
    ch_compression = new Fl_Choice(L - M - 150, 476, 150, 26, "Compression:"); ch_compression->add("None"); ch_compression->add("Lossless"); ch_compression->value(1);
    ch_compression->tooltip("Lossless: about half the size, same pixels.\nNone: the most compatible.");
    bar = new Fl_Progress(M, 572, W - 300, 24); bar->selection_color(fl_rgb_color(60, 130, 220)); bar->minimum(0); bar->maximum(1);
    b_open = new Fl_Button(L - M - 290, 568, 150, 32, "Open folder"); b_open->callback(open_folder);
    b_convert = new Fl_Return_Button(L - M - 130, 568, 130, 32, "Convert"); b_convert->callback(convert);
    summary = new Fl_Box(M, 606, W, 22, "Ready."); summary->align(FL_ALIGN_LEFT | FL_ALIGN_INSIDE | FL_ALIGN_CLIP); summary->labelsize(12);
    for (Fl_Button *b : {(Fl_Button *)b_files, (Fl_Button *)b_folder, (Fl_Button *)b_clear}) b->clear_visible_focus();
    f->end(); f->resizable(list); f->size_range(640, 540); f->callback(close_window); f->xclass("tz8-converter");
#ifdef TZ8_ICON
    { static Fl_PNG_Image ico(TZ8_ICON); if (!ico.fail()) f->icon(&ico); }
#endif
    update(); { char *none[] = {argv[0], nullptr}; f->show(1, none); }
    std::vector<std::string> initial; for (int i = rest > 0 ? rest : 1; i < argc; i++) initial.push_back(argv[i]);
    if (!initial.empty()) add_paths(initial);
    while (Fl::wait() > 0) {}
    if (worker.joinable()) worker.join();
    return 0;
}
