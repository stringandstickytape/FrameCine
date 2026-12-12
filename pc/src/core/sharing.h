#pragma once

#include <string>
#include <string_view>
#include "json.h"

namespace pcw {

// The monitor grant lasts only for this process. Application filters never hide
// other windows visible on a shared monitor, or isolate system audio.
struct Sharing {
    bool monitors = false;
    bool view_only = false;
    bool restricted = false;
    std::string apps;
    std::string prefix;

    bool accepts_input(bool sending, bool streamed) const {
        return sending && streamed && !view_only;
    }

    bool allows(std::string_view exe, std::string_view title) const {
        if (!title.starts_with(prefix)) return false;
        if (!restricted) return true;
        if (exe.empty()) return false;
        std::string_view rest = apps;
        while (!rest.empty()) {
            const auto end = rest.find_first_of(",;");
            auto item = rest.substr(0, end);
            while (!item.empty() && item.front() == ' ') item.remove_prefix(1);
            while (!item.empty() && item.back() == ' ') item.remove_suffix(1);
            if (equal_name(item, exe)) return true;
            if (end == rest.npos) break;
            rest.remove_prefix(end + 1);
        }
        return false;
    }

    std::string encode() const {
        return json::Value::object().set("view_only", view_only).set("restricted", restricted)
            .set("apps", apps).set("prefix", prefix).dump();
    }

    static Sharing decode(const std::string& data) {
        auto v = json::parse(data);
        if (!v || !v->get("view_only") || !v->get("view_only")->is_bool() ||
            !v->get("restricted") || !v->get("restricted")->is_bool() ||
            !v->get("apps") || !v->get("apps")->is_string() ||
            !v->get("prefix") || !v->get("prefix")->is_string() ||
            v->str("apps").size() > 4096 || v->str("prefix").size() > 4096) {
            return {false, true, true, {}, {}};  // damaged file: no input and no apps
        }
        return {false, v->flag("view_only"), v->flag("restricted"), v->str("apps"), v->str("prefix")};
    }

private:
    static bool equal_name(std::string_view a, std::string_view b) {
        auto lower = [](char c) { return c >= 'A' && c <= 'Z' ? c - 'A' + 'a' : c; };
        if (a.size() != b.size()) return false;
        for (size_t i = 0; i < a.size(); ++i)
            if (lower(a[i]) != lower(b[i])) return false;
        return true;
    }
};

}  // namespace pcw
