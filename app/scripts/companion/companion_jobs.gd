extends RefCounted

## The companion's jobs and the provider object each one gets (docs/companion.md, "In the player"; design 11.1).
## Four jobs, each with its own provider (which decides the API key), model and thinking level, from the [companion]
## settings: "companion" (remarks and replies), "notes" (the wrap-up and tidying), "lookup" (looking things up) and
## "prepare" (the preparation pass that listens to the programme first: docs/companion-prepare.md).
## The key comes from the key store (companion_keys.gd), never from the settings.
##
## A provider is known here by the name the key store and the settings use ("anthropic", "openai", "google"). A
## provider's script is loaded by path only when the file is there (ResourceLoader.exists), so a vendor whose code is
## not in this build shows as unavailable and nothing breaks; scripts added later are picked up with no change here.
## Each job offers its own providers (providers_for): the preparation pass only Google's, the others not Google's.
##
##   var jobs := preload("res://scripts/companion/companion_jobs.gd").new(main.settings)
##   jobs.provider_for(job) -> a companion_provider.gd object for "companion" or "notes", a companion_prepare.gd
##                             object for "prepare", or null (no key, or no implementation for the chosen provider)
##   jobs.lookup_for() -> a companion_lookup.gd object for the lookup job, or null
##   jobs.job(job) -> {provider, model ("" = the provider's default), effort}
##   jobs.why_not(job) -> "" or why the job cannot run: "no_implementation" or "no_key"
##   static: JOBS, PROVIDERS (every provider with a key), providers_for(job), implemented(provider, job) -> bool,
##           models(provider, job) -> [{id, name}], efforts(provider, job) -> [String], provider_label(provider),
##           default_effort(job)
## Tests: `test_factory` (a Callable (job) -> object or null) replaces the whole lookup for every job.

const Keys := preload("res://scripts/companion/companion_keys.gd")

const JOBS: Array[String] = ["companion", "notes", "lookup", "prepare"]
const PROVIDERS: Array[String] = ["anthropic", "openai", "google"]
const JOB_PROVIDERS := {"companion": ["anthropic", "openai"], "notes": ["anthropic", "openai"],
	"lookup": ["anthropic", "openai"], "prepare": ["google"]}
const DEFAULT_PROVIDER := {"companion": "anthropic", "notes": "anthropic", "lookup": "openai", "prepare": "google"}
const DEFAULT_EFFORT := "low"
## The preparation pass runs once, before playback: medium (companion_prepare_gemini.gd DEFAULT_MODEL has why).
const JOB_EFFORT := {"prepare": "medium"}
## Provider -> job kind -> script path. "model" serves the companion and notes jobs; "lookup" the lookup job;
## "prepare" the preparation pass.
const SCRIPTS := {
	"anthropic": {"model": "res://scripts/companion/companion_provider_claude.gd"},
	"openai": {"model": "res://scripts/companion/companion_provider_openai.gd",
		"lookup": "res://scripts/companion/companion_lookup_openai.gd"},
	"google": {"prepare": "res://scripts/companion/companion_prepare_gemini.gd"},
}
const LABELS := {"anthropic": "Anthropic", "openai": "OpenAI", "google": "Google Gemini"}

## (job) -> object or null, for tests: used instead of the scripts and the keys when set.
static var test_factory: Callable

## Anything with get_value(section, key, default): the app's settings.
var settings: Object


func _init(p_settings: Object) -> void:
	settings = p_settings


static func provider_label(provider: String) -> String:
	return str(LABELS.get(provider, provider))


static func providers_for(job_name: String) -> Array:
	return (JOB_PROVIDERS.get(job_name, PROVIDERS) as Array).duplicate()


static func default_effort(job_name: String) -> String:
	return str(JOB_EFFORT.get(job_name, DEFAULT_EFFORT))


static func _kind(job: String) -> String:
	if job == "lookup" or job == "prepare":
		return job
	return "model"


static func script_path(provider: String, job: String) -> String:
	return str((SCRIPTS.get(provider, {}) as Dictionary).get(_kind(job), ""))


static func implemented(provider: String, job: String) -> bool:
	var p := script_path(provider, job)
	return p != "" and ResourceLoader.exists(p)


## A provider object for listing (no key): its models() and efforts(). null when not implemented.
static func _lister(provider: String, job: String) -> Object:
	if not implemented(provider, job):
		return null
	var s: Variant = load(script_path(provider, job))
	return (s as GDScript).new("") if s is GDScript else null


static func models(provider: String, job: String) -> Array:
	var o := _lister(provider, job)
	return (o.call("models") as Array).duplicate() if o != null and o.has_method("models") else []


static func efforts(provider: String, job: String) -> Array:
	var o := _lister(provider, job)
	return (o.call("efforts") as Array).duplicate() if o != null and o.has_method("efforts") else []


## {provider, model, effort} of a job from the settings.
func job(name: String) -> Dictionary:
	var provider := str(_setting_or(name + "_provider", DEFAULT_PROVIDER.get(name, "anthropic")))
	if not provider in providers_for(name):
		provider = str(DEFAULT_PROVIDER.get(name, "anthropic"))
	return {"provider": provider, "model": str(_setting_or(name + "_model", "")),
		"effort": str(_setting_or(name + "_effort", default_effort(name)))}


func why_not(name: String) -> String:
	if test_factory.is_valid():
		return ""
	var p := str(job(name)["provider"])
	if not implemented(p, name):
		return "no_implementation"
	if not Keys.has_key(p):
		return "no_key"
	return ""


func provider_for(name: String) -> Object:
	if name == "lookup":
		return lookup_for()
	return _make(name)


func lookup_for() -> Object:
	return _make("lookup")


func _make(name: String) -> Object:
	if test_factory.is_valid():
		return test_factory.call(name)
	if why_not(name) != "":
		return null
	var p := str(job(name)["provider"])
	var s: Variant = load(script_path(p, name))
	return (s as GDScript).new(Keys.get_key(p)) if s is GDScript else null


func _setting_or(key: String, default: Variant) -> Variant:
	return settings.get_value("companion", key, default) if settings != null else default
