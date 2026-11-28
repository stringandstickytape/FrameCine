// The companion's API keys sent to the headset (docs/pc-windows.md, "API keys"): the rules a key must meet (the same
// as the headset's key store, app/scripts/companion/companion_keys.gd), the messages that carry and clear one, and
// the headset's answers. A key is typed into the window, sent once on the control connection and wiped here: it is
// never kept on the PC, logged, or part of any answer.
#pragma once

#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "json.h"

namespace pcw::api_keys {

// The providers, in the order the window lists them.
struct Provider {
    const char* id;    // as the protocol has it
    const wchar_t* label;
};
// "google" is the companion's preparation pass (Gemini: docs/companion-prepare.md).
inline constexpr Provider kProviders[] = {
    {"anthropic", L"Anthropic"}, {"openai", L"OpenAI"}, {"google", L"Google Gemini"}};
inline constexpr size_t kMaxLength = 512;

bool is_provider(std::string_view id);
// Spaces, tabs and new lines at both ends taken off (a paste brings them).
std::string trimmed(std::string_view key);
// "" when the headset would take `key` (after trimming) for `provider`, else why not, in the headset's words.
std::string check(std::string_view provider, std::string_view key);

// The line {"t":"api_key","provider":...,"key":...} (the key trimmed; call check() first: the key must be printable
// ASCII), without its \n. The caller wipes it once sent (wipe()).
std::string make_set_line(std::string_view provider, std::string_view key);
// {"t":"api_key_clear","provider":...}
json::Value make_clear(std::string_view provider);

// One provider in the headset's `api_keys`.
struct Status {
    std::string provider;
    bool set = false;
    std::string about;  // the headset's words: "set, ends in ...abcd", "not set"
};
// `api_keys` {list: [{provider, set, about}]}: the known providers in it, in the order given; nothing when the message
// is no `api_keys`. Unknown providers are skipped; `about` is cut to 80 bytes.
std::optional<std::vector<Status>> parse_status(const json::Value& m);

// `api_key_ack` {provider, ok, why}.
struct Ack {
    std::string provider;
    bool ok = false;
    std::string why;
};
std::optional<Ack> parse_ack(const json::Value& m);

// Overwrites a string's bytes (and its capacity) with zeros, then empties it; the compiler may not skip it.
void wipe(std::string& s);
void wipe(std::wstring& s);

}  // namespace pcw::api_keys
