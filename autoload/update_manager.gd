extends Node
## Windows release updater. Packaged builds check GitHub once per launch,
## download updates into user://, verify SHA-256, and swap executables only
## after the running game exits. Editor and source-project runs stay disabled.

signal state_changed(state_name: String, message: String)
signal update_ready(version: String)

const STATE_DISABLED := "disabled"
const STATE_IDLE := "idle"
const STATE_CHECKING := "checking"
const STATE_UP_TO_DATE := "up_to_date"
const STATE_DOWNLOADING := "downloading"
const STATE_READY := "ready"
const STATE_APPLYING := "applying"
const STATE_OFFLINE := "offline"
const STATE_ERROR := "error"

const RELEASE_API_URL := "https://api.github.com/repos/vexonastudios/family-paintball-showdown-releases/releases/latest"
const RELEASE_DOWNLOAD_PREFIX := "https://github.com/vexonastudios/family-paintball-showdown-releases/releases/download/"
const RELEASE_PAGE_URL := "https://github.com/vexonastudios/family-paintball-showdown-releases/releases/latest"
const EXECUTABLE_ASSET_NAME := "PaintballPartyLAN.exe"
const CHECKSUM_ASSET_NAME := "PaintballPartyLAN.exe.sha256"
const INITIAL_CHECK_DELAY_SECONDS := 1.25
const REQUEST_TIMEOUT_SECONDS := 12.0
const UPDATE_DIRECTORY := "user://updates"
const STAGED_EXECUTABLE_NAME := "PaintballPartyLAN.update.exe"
const HELPER_SCRIPT_NAME := "apply_update.ps1"
const LOG_NAME := "update.log"

const HELPER_SCRIPT := """param(
    [Parameter(Mandatory=$true)][int]$GameProcessId,
    [Parameter(Mandatory=$true)][string]$Source,
    [Parameter(Mandatory=$true)][string]$Target,
    [Parameter(Mandatory=$true)][string]$ExpectedSha256,
    [Parameter(Mandatory=$true)][string]$LogPath
)
$ErrorActionPreference = "Stop"
function Write-UpdateLog([string]$Message) {
    Add-Content -LiteralPath $LogPath -Value "$(Get-Date -Format o) $Message" -Encoding UTF8
}
try {
    Write-UpdateLog "Waiting for game process $GameProcessId to exit."
    $stillRunning = $true
    for ($attempt = 0; $attempt -lt 240; $attempt++) {
        if ($null -eq (Get-Process -Id $GameProcessId -ErrorAction SilentlyContinue)) {
            $stillRunning = $false
            break
        }
        Start-Sleep -Milliseconds 250
    }
    if ($stillRunning) { throw "The game did not exit within 60 seconds." }

    $sourceHash = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($sourceHash -ne $ExpectedSha256.ToLowerInvariant()) { throw "Downloaded update checksum changed before installation." }

    $backup = "$Target.previous.exe"
    if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Force }
    if (Test-Path -LiteralPath $Target) { Move-Item -LiteralPath $Target -Destination $backup -Force }
    try {
        Copy-Item -LiteralPath $Source -Destination $Target -Force
        $installedHash = (Get-FileHash -LiteralPath $Target -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($installedHash -ne $ExpectedSha256.ToLowerInvariant()) { throw "Installed update checksum did not match." }
        $newGame = Start-Process -FilePath $Target -PassThru
        Start-Sleep -Seconds 2
        if ($newGame.HasExited) { throw "The updated game exited during its startup check." }
        Remove-Item -LiteralPath $Source -Force -ErrorAction SilentlyContinue
        Write-UpdateLog "Update installed and restarted successfully."
    } catch {
        Remove-Item -LiteralPath $Target -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $backup) { Move-Item -LiteralPath $backup -Destination $Target -Force }
        if (Test-Path -LiteralPath $Target) { Start-Process -FilePath $Target | Out-Null }
        throw
    }
} catch {
    Write-UpdateLog "Update failed: $($_.Exception.Message)"
    exit 1
}
"""

var state: String = STATE_DISABLED
var status_message: String = "Automatic updates are available in packaged Windows builds."
var current_version: String = ""
var available_version: String = ""
var release_page_url: String = RELEASE_PAGE_URL
var expected_executable_sha256: String = ""
var staged_executable_path: String = ""

var _check_request: HTTPRequest
var _download_request: HTTPRequest
var _executable_download_url: String = ""
var _checksum_download_url: String = ""
var _download_phase: String = ""
var _install_deferred_for_session: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	current_version = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_check_request = HTTPRequest.new()
	_check_request.name = "ReleaseCheckRequest"
	_check_request.timeout = REQUEST_TIMEOUT_SECONDS
	_check_request.request_completed.connect(_on_release_check_completed)
	add_child(_check_request)
	_download_request = HTTPRequest.new()
	_download_request.name = "UpdateDownloadRequest"
	_download_request.timeout = 0.0
	_download_request.request_completed.connect(_on_download_completed)
	add_child(_download_request)
	if is_store_managed_runtime():
		_set_state(
			STATE_DISABLED,
			"Chromebook updates are managed by Google Play. Test APKs are replaced manually until the store edition is published."
		)
		return
	if not is_supported_runtime():
		_set_state(
			STATE_DISABLED,
			"Source/editor preview: update installation is inactive here. Your saved automatic-install preference applies to the installed Windows game."
		)
		return
	get_tree().auto_accept_quit = false
	_set_state(STATE_IDLE, "Automatic updates are ready.")
	call_deferred(&"_begin_initial_check")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_supported_runtime():
		request_application_exit()


func _begin_initial_check() -> void:
	await get_tree().create_timer(INITIAL_CHECK_DELAY_SECONDS).timeout
	check_for_updates()


func is_supported_runtime() -> bool:
	return _supports_runtime_features(
		OS.has_feature("windows"),
		OS.has_feature("template"),
		Engine.is_editor_hint()
	)


func is_store_managed_runtime() -> bool:
	return _uses_store_updates_features(
		OS.has_feature("android"),
		OS.has_feature("template"),
		Engine.is_editor_hint()
	)


static func _uses_store_updates_features(android: bool, export_template: bool, editor_hint: bool) -> bool:
	return android and export_template and not editor_hint


static func _supports_runtime_features(windows: bool, export_template: bool, editor_hint: bool) -> bool:
	# Godot calls exported non-editor binaries "template" builds. "Standalone"
	# describes the concept in the docs, but it is not an OS feature tag.
	return windows and export_template and not editor_hint


func check_for_updates(force: bool = false) -> void:
	if not is_supported_runtime():
		_set_state(
			STATE_DISABLED,
			"Source/editor preview: use an installed Windows build to check and install public releases."
		)
		return
	if not force and state in [STATE_CHECKING, STATE_DOWNLOADING, STATE_READY, STATE_APPLYING]:
		return
	_reset_release_details()
	_set_state(STATE_CHECKING, "Checking for game updates...")
	var error := _check_request.request(RELEASE_API_URL, _github_headers())
	if error != OK:
		_set_state(STATE_OFFLINE, "Could not reach GitHub. Play offline and try again later.")


func get_download_progress() -> float:
	if state != STATE_DOWNLOADING or _download_phase != "executable":
		return 0.0
	var total := _download_request.get_body_size()
	if total <= 0:
		return -1.0
	return clampf(float(_download_request.get_downloaded_bytes()) / float(total), 0.0, 1.0)


func get_auto_install_enabled() -> bool:
	var settings := get_node_or_null("/root/SettingsManager")
	return bool(settings.get("auto_install_updates")) if settings != null else true


func set_auto_install_enabled(enabled: bool) -> void:
	var settings := get_node_or_null("/root/SettingsManager")
	if settings != null:
		settings.set("auto_install_updates", enabled)
		settings.call(&"save_settings")
	if state == STATE_READY:
		_set_state(STATE_READY, _ready_status_message())


func defer_ready_update_for_session() -> void:
	_install_deferred_for_session = true


func request_application_exit() -> bool:
	if state == STATE_READY and get_auto_install_enabled() and not _install_deferred_for_session:
		if apply_ready_update():
			return true
	get_tree().quit()
	return true


func apply_ready_update() -> bool:
	if state != STATE_READY or not FileAccess.file_exists(staged_executable_path):
		_set_state(STATE_ERROR, "The downloaded update is missing. Try downloading it again.")
		return false
	if FileAccess.get_sha256(staged_executable_path).to_lower() != expected_executable_sha256:
		_set_state(STATE_ERROR, "The downloaded update did not pass its safety check.")
		return false
	var target_path := OS.get_executable_path()
	if not _destination_is_writable(target_path):
		_set_state(STATE_ERROR, "This game folder is read-only. Move the game to your Documents folder and retry.")
		return false
	var helper_path := UPDATE_DIRECTORY.path_join(HELPER_SCRIPT_NAME)
	var helper := FileAccess.open(helper_path, FileAccess.WRITE)
	if helper == null:
		_set_state(STATE_ERROR, "Could not prepare the safe update helper.")
		return false
	helper.store_string(HELPER_SCRIPT)
	helper.close()
	var arguments := PackedStringArray([
		"-NoProfile",
		"-NonInteractive",
		"-ExecutionPolicy", "Bypass",
		"-WindowStyle", "Hidden",
		"-File", ProjectSettings.globalize_path(helper_path),
		"-GameProcessId", str(OS.get_process_id()),
		"-Source", ProjectSettings.globalize_path(staged_executable_path),
		"-Target", target_path,
		"-ExpectedSha256", expected_executable_sha256,
		"-LogPath", ProjectSettings.globalize_path(UPDATE_DIRECTORY.path_join(LOG_NAME)),
	])
	var helper_process_id := OS.create_process("powershell.exe", arguments, false)
	if helper_process_id <= 0:
		_set_state(STATE_ERROR, "Windows could not start the safe update helper.")
		return false
	_set_state(STATE_APPLYING, "Restarting into Family Paintball Showdown %s..." % available_version)
	get_tree().quit()
	return true


func open_release_page() -> void:
	OS.shell_open(release_page_url if not release_page_url.is_empty() else RELEASE_PAGE_URL)


func _on_release_check_completed(
		result: int,
		response_code: int,
		_headers: PackedStringArray,
		body: PackedByteArray
	) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_set_state(STATE_OFFLINE, "Update check unavailable. You can keep playing offline.")
		return
	var payload_variant: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not payload_variant is Dictionary:
		_set_state(STATE_ERROR, "GitHub returned an unreadable update response.")
		return
	var payload := payload_variant as Dictionary
	var released_version := normalize_version(str(payload.get("tag_name", "")))
	if released_version.is_empty():
		_set_state(STATE_ERROR, "GitHub returned a release without a valid version.")
		return
	if not is_version_newer(released_version, current_version):
		_set_state(STATE_UP_TO_DATE, "Family Paintball Showdown %s is up to date." % current_version)
		return
	var manifest := release_manifest(payload)
	if manifest.is_empty():
		_set_state(STATE_ERROR, "The latest release is missing its automatic-update files.")
		return
	available_version = str(manifest.get("version", ""))
	release_page_url = str(manifest.get("release_url", RELEASE_PAGE_URL))
	_executable_download_url = str(manifest.get("executable_url", ""))
	_checksum_download_url = str(manifest.get("checksum_url", ""))
	_download_checksum()


func _download_checksum() -> void:
	_download_phase = "checksum"
	_set_state(STATE_DOWNLOADING, "Preparing Family Paintball Showdown %s..." % available_version)
	_download_request.download_file = ""
	var error := _download_request.request(_checksum_download_url, _github_headers())
	if error != OK:
		_set_state(STATE_ERROR, "Could not download the update safety checksum.")


func _download_executable() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(UPDATE_DIRECTORY))
	staged_executable_path = UPDATE_DIRECTORY.path_join(STAGED_EXECUTABLE_NAME)
	if FileAccess.file_exists(staged_executable_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(staged_executable_path))
	_download_phase = "executable"
	_download_request.download_file = staged_executable_path
	_set_state(STATE_DOWNLOADING, "Downloading Family Paintball Showdown %s..." % available_version)
	var error := _download_request.request(_executable_download_url, _github_headers())
	if error != OK:
		_download_request.download_file = ""
		_set_state(STATE_ERROR, "Could not begin downloading the game update.")


func _on_download_completed(
		result: int,
		response_code: int,
		_headers: PackedStringArray,
		body: PackedByteArray
	) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_download_request.download_file = ""
		_set_state(STATE_OFFLINE, "The update download was interrupted. Play offline or retry later.")
		return
	if _download_phase == "checksum":
		expected_executable_sha256 = parse_sha256(body.get_string_from_utf8())
		if expected_executable_sha256.is_empty():
			_set_state(STATE_ERROR, "The release checksum is invalid; the update was not installed.")
			return
		_download_executable()
		return
	_download_request.download_file = ""
	if not FileAccess.file_exists(staged_executable_path):
		_set_state(STATE_ERROR, "The game update download did not create a file.")
		return
	var actual_sha256 := FileAccess.get_sha256(staged_executable_path).to_lower()
	if actual_sha256 != expected_executable_sha256:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(staged_executable_path))
		_set_state(STATE_ERROR, "The update failed its safety check and was discarded.")
		return
	_install_deferred_for_session = false
	_set_state(STATE_READY, _ready_status_message())
	update_ready.emit(available_version)


func _ready_status_message() -> String:
	if get_auto_install_enabled():
		return "Family Paintball Showdown %s is downloaded and verified. It will install automatically when you close the game." % available_version
	return "Family Paintball Showdown %s is downloaded and verified. Choose Restart & Update when you are ready." % available_version


func _destination_is_writable(target_path: String) -> bool:
	var probe_path := target_path.get_base_dir().path_join(".paintball_update_write_test")
	var probe := FileAccess.open(probe_path, FileAccess.WRITE)
	if probe == null:
		return false
	probe.store_string("ok")
	probe.close()
	DirAccess.remove_absolute(probe_path)
	return true


func _github_headers() -> PackedStringArray:
	return PackedStringArray([
		"Accept: application/vnd.github+json",
		"X-GitHub-Api-Version: 2022-11-28",
		"User-Agent: FamilyPaintballShowdown/%s" % current_version,
	])


func _reset_release_details() -> void:
	available_version = ""
	release_page_url = RELEASE_PAGE_URL
	expected_executable_sha256 = ""
	_executable_download_url = ""
	_checksum_download_url = ""
	_download_phase = ""


func _set_state(next_state: String, message: String) -> void:
	state = next_state
	status_message = message
	state_changed.emit(state, status_message)


static func release_manifest(payload: Dictionary) -> Dictionary:
	if bool(payload.get("draft", false)) or bool(payload.get("prerelease", false)):
		return {}
	var version := normalize_version(str(payload.get("tag_name", "")))
	if version.is_empty():
		return {}
	var executable_url := ""
	var checksum_url := ""
	var assets_variant: Variant = payload.get("assets", [])
	if assets_variant is Array:
		for asset_variant in assets_variant:
			if not asset_variant is Dictionary:
				continue
			var asset := asset_variant as Dictionary
			var asset_name := str(asset.get("name", ""))
			var asset_url := str(asset.get("browser_download_url", ""))
			if not is_trusted_release_download(asset_url):
				continue
			if asset_name == EXECUTABLE_ASSET_NAME:
				executable_url = asset_url
			elif asset_name == CHECKSUM_ASSET_NAME:
				checksum_url = asset_url
	if executable_url.is_empty() or checksum_url.is_empty():
		return {}
	return {
		"version": version,
		"release_url": str(payload.get("html_url", RELEASE_PAGE_URL)),
		"executable_url": executable_url,
		"checksum_url": checksum_url,
	}


static func is_trusted_release_download(url: String) -> bool:
	return url.begins_with(RELEASE_DOWNLOAD_PREFIX) and not url.contains("..")


static func parse_sha256(contents: String) -> String:
	var candidate := contents.strip_edges().split(" ", false)[0].to_lower()
	if candidate.length() != 64:
		return ""
	for character in candidate:
		if not str(character) in "0123456789abcdef":
			return ""
	return candidate


static func normalize_version(raw_version: String) -> String:
	var normalized := raw_version.strip_edges()
	if normalized.to_lower().begins_with("v"):
		normalized = normalized.substr(1)
	return normalized


static func is_version_newer(candidate_raw: String, current_raw: String) -> bool:
	var candidate := _version_parts(candidate_raw)
	var current := _version_parts(current_raw)
	if candidate.is_empty() or current.is_empty():
		return false
	for index in 3:
		if int(candidate[index]) != int(current[index]):
			return int(candidate[index]) > int(current[index])
	var candidate_prerelease := str(candidate[3])
	var current_prerelease := str(current[3])
	if candidate_prerelease.is_empty() != current_prerelease.is_empty():
		return candidate_prerelease.is_empty()
	if candidate_prerelease.is_empty():
		return false
	return candidate_prerelease.naturalnocasecmp_to(current_prerelease) > 0


static func _version_parts(raw_version: String) -> Array:
	var normalized := normalize_version(raw_version)
	if normalized.is_empty():
		return []
	var version_sections := normalized.split("-", true, 1)
	var core_sections := str(version_sections[0]).split(".", false)
	if core_sections.is_empty() or core_sections.size() > 3:
		return []
	var parts: Array = []
	for section in core_sections:
		var numeric_section := str(section)
		if not numeric_section.is_valid_int():
			return []
		parts.append(int(numeric_section))
	while parts.size() < 3:
		parts.append(0)
	parts.append(str(version_sections[1]) if version_sections.size() > 1 else "")
	return parts
