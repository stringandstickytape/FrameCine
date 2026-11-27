#include "api_keys.h"

namespace pcw::api_keys {

bool is_provider(std::string_view id) {
    for (const auto& p : kProviders) {
        if (id == p.id) return true;
    }
    return false;
}

std::string trimmed(std::string_view key) {
    // As Godot's strip_edges(): everything up to and including a space, at both ends.
    auto blank = [](char c) { return static_cast<unsigned char>(c) <= 0x20; };
    size_t a = 0, b = key.size();
    while (a < b && blank(key[a])) ++a;
    while (b > a && blank(key[b - 1])) --b;
    return std::string(key.substr(a, b - a));
}

std::string check(std::string_view provider, std::string_view key) {
    if (!is_provider(provider)) return "unknown provider";
    const std::string k = trimmed(key);
    std::string why;
    size_t chars = 0;  // in code points, as the headset counts
    for (char c : k) {
        if ((static_cast<unsigned char>(c) & 0xC0) != 0x80) ++chars;
    }
    if (k.empty()) why = "the key is empty";
    else if (chars > kMaxLength) why = "the key is longer than 512 characters";
    else {
        for (char c : k) {
            const auto u = static_cast<unsigned char>(c);
            if (u < 0x21 || u > 0x7E) {
                why = "the key has characters outside printable ASCII";
                break;
            }
        }
    }
    std::string copy = k;
    wipe(copy);
    return why;
}

std::string make_set_line(std::string_view provider, std::string_view key) {
    // Built in one buffer reserved up front, so no copy of the key is left behind in freed memory by a reallocation
    // or a json::Value; the key's escaping is done here (a checked key is printable ASCII: only " and \).
    std::string k = trimmed(key);
    const std::string head = "{\"t\":\"api_key\",\"provider\":" + json::quote(provider) + ",\"key\":\"";
    std::string line;
    line.reserve(head.size() + 2 * k.size() + 8);
    line += head;
    for (char c : k) {
        if (c == '"' || c == '\\') line += '\\';
        line += c;
    }
    line += "\"}";
    wipe(k);
    return line;
}

json::Value make_clear(std::string_view provider) {
    json::Value v = json::Value::object();
    v.set("t", "api_key_clear").set("provider", std::string(provider));
    return v;
}

std::optional<std::vector<Status>> parse_status(const json::Value& m) {
    if (!m.is_object() || m.str("t") != "api_keys") return std::nullopt;
    std::vector<Status> out;
    const json::Value* list = m.get("list");
    if (!list || !list->is_array()) return out;
    for (const auto& e : list->items()) {
        if (!e.is_object() || !is_provider(e.str("provider"))) continue;
        Status s;
        s.provider = e.str("provider");
        s.set = e.flag("set");
        s.about = e.str("about").substr(0, 80);
        out.push_back(std::move(s));
    }
    return out;
}

std::optional<Ack> parse_ack(const json::Value& m) {
    if (!m.is_object() || m.str("t") != "api_key_ack") return std::nullopt;
    Ack a;
    a.provider = m.str("provider");
    a.ok = m.flag("ok");
    a.why = m.str("why").substr(0, 200);
    return a;
}

namespace {
template <class S>
void wipe_any(S& s) {
    s.resize(s.capacity());
    volatile auto* p = s.data();
    for (size_t i = 0; i < s.size(); ++i) p[i] = 0;
    s.clear();
}
}  // namespace

void wipe(std::string& s) { wipe_any(s); }
void wipe(std::wstring& s) { wipe_any(s); }

}  // namespace pcw::api_keys
