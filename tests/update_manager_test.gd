extends SceneTree
## Deterministic updater checks. Network requests and process replacement are
## deliberately not performed; the release contract and safety boundaries are
## validated with representative GitHub payloads and the real menu scene.

const UPDATE_MANAGER_SCRIPT: Script = preload("res://autoload/update_manager.gd")
const MENU_SCENE: PackedScene = preload("res://scenes/menus/network_menu.tscn")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	print("[Updates] Starting packaged updater and release-pipeline checks")
	_check_version_ordering()
	_check_release_contract()
	_check_install_safety_contract()
	_check_chromebook_export_contract()
	await _check_menu_presentation()
	_check_release_pipeline()
	if _failures.is_empty():
		print("[Updates] Automatic update and tagged-release checks passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check_version_ordering() -> void:
	_check(UPDATE_MANAGER_SCRIPT.normalize_version("v0.7.1") == "0.7.1", "Release tags normalize without their v prefix")
	_check(UPDATE_MANAGER_SCRIPT.is_version_newer("0.7.1", "0.7.0-dev"), "A newer patch release updates the previous development build")
	_check(UPDATE_MANAGER_SCRIPT.is_version_newer("0.8.0", "0.7.9"), "A newer minor version is detected")
	_check(UPDATE_MANAGER_SCRIPT.is_version_newer("1.0.0", "0.99.99"), "A newer major version is detected")
	_check(UPDATE_MANAGER_SCRIPT.is_version_newer("0.7.1", "0.7.1-rc1"), "A stable build supersedes its prerelease")
	_check(not UPDATE_MANAGER_SCRIPT.is_version_newer("0.7.1", "0.7.1"), "The current release never updates itself")
	_check(not UPDATE_MANAGER_SCRIPT.is_version_newer("0.7.0", "0.7.1"), "Older releases are rejected")
	_check(not UPDATE_MANAGER_SCRIPT.is_version_newer("not-a-version", "0.7.1"), "Malformed release versions are rejected")
	var current_version := str(ProjectSettings.get_setting("application/config/version"))
	_check(UPDATE_MANAGER_SCRIPT.is_version_newer(_next_patch_version(current_version), current_version), "The next normal release will activate this updater-enabled build")


func _check_release_contract() -> void:
	var digest := "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
	_check(UPDATE_MANAGER_SCRIPT.parse_sha256("%s  PaintballPartyLAN.exe\n" % digest) == digest, "EXE checksum files use the standard SHA-256 format")
	_check(UPDATE_MANAGER_SCRIPT.parse_sha256("unsafe") == "", "Malformed update checksums are rejected")
	var release_download_root := "https://github.com/vexonastudios/family-paintball-showdown-releases/releases/download/v0.8.0/"
	var payload := {
		"draft": false,
		"prerelease": false,
		"tag_name": "v0.8.0",
		"html_url": "https://github.com/vexonastudios/family-paintball-showdown-releases/releases/tag/v0.8.0",
		"assets": [
			{"name": "PaintballPartyLAN.exe", "browser_download_url": release_download_root + "PaintballPartyLAN.exe"},
			{"name": "PaintballPartyLAN.exe.sha256", "browser_download_url": release_download_root + "PaintballPartyLAN.exe.sha256"},
		],
	}
	var manifest: Dictionary = UPDATE_MANAGER_SCRIPT.release_manifest(payload)
	_check(manifest.get("version", "") == "0.8.0", "A normal public GitHub release resolves to an update manifest")
	_check(str(manifest.get("executable_url", "")).ends_with("PaintballPartyLAN.exe"), "The updater selects the standalone Windows EXE")
	_check(str(manifest.get("checksum_url", "")).ends_with("PaintballPartyLAN.exe.sha256"), "The updater requires a separate EXE checksum")
	var unsafe_payload := payload.duplicate(true)
	unsafe_payload["assets"][0]["browser_download_url"] = "https://example.com/PaintballPartyLAN.exe"
	_check(UPDATE_MANAGER_SCRIPT.release_manifest(unsafe_payload).is_empty(), "Update binaries from untrusted hosts are rejected")
	var prerelease_payload := payload.duplicate(true)
	prerelease_payload["prerelease"] = true
	_check(UPDATE_MANAGER_SCRIPT.release_manifest(prerelease_payload).is_empty(), "Prereleases never enter the normal automatic-update channel")
	var updater := root.get_node_or_null("UpdateManager")
	if updater != null:
		var older_payload := {
			"draft": false,
			"prerelease": false,
			"tag_name": "v0.7.0-dev",
			"assets": [],
		}
		updater.call(&"_on_release_check_completed", HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(older_payload).to_utf8_buffer())
		_check(str(updater.get("state")) == "up_to_date", "An older legacy release without updater assets is ignored cleanly")


func _check_install_safety_contract() -> void:
	var updater := root.get_node_or_null("UpdateManager")
	_check(updater != null, "UpdateManager is registered as a startup service")
	if updater == null:
		return
	_check(str(updater.get("current_version")) == str(ProjectSettings.get_setting("application/config/version")), "Updater and packaged application read the same version")
	_check(not bool(updater.call(&"is_supported_runtime")), "Source and test runs never attempt to replace the editor executable")
	_check(
		bool(UPDATE_MANAGER_SCRIPT.call(&"_supports_runtime_features", true, true, false)),
		"A Windows export-template build enables the updater"
	)
	_check(
		not bool(UPDATE_MANAGER_SCRIPT.call(&"_supports_runtime_features", true, false, false)),
		"A Windows editor/source run keeps executable replacement disabled"
	)
	_check(
		bool(UPDATE_MANAGER_SCRIPT.call(&"_uses_store_updates_features", true, true, false)),
		"An exported Chromebook build delegates updates to Google Play"
	)
	_check(
		not bool(UPDATE_MANAGER_SCRIPT.call(&"_uses_store_updates_features", true, false, true)),
		"Android editor/source runs do not pretend to be store-managed builds"
	)
	var settings := root.get_node_or_null("SettingsManager")
	_check(
		settings != null and bool(updater.call(&"get_auto_install_enabled")) == bool(settings.get("auto_install_updates")),
		"Automatic-install preference is persisted through the shared PC settings"
	)
	_check(updater.has_method(&"request_application_exit"), "Every packaged close path can safely finish a ready automatic update")
	var helper_script := str(UPDATE_MANAGER_SCRIPT.get("HELPER_SCRIPT"))
	_check(helper_script.contains("Get-FileHash") and helper_script.contains("SHA256"), "Windows helper verifies the staged EXE again before replacement")
	_check(helper_script.contains("previous.exe") and helper_script.contains("Move-Item"), "Windows helper preserves and restores the previous executable")
	_check(helper_script.contains("Start-Process") and helper_script.contains("HasExited"), "Windows helper validates the restarted game before accepting the update")


func _check_chromebook_export_contract() -> void:
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(presets.contains('name="Windows Desktop"') and presets.contains('export_path="builds/PaintballPartyLAN.exe"'), "Chromebook support preserves the established Windows export")
	_check(presets.contains('name="Chromebook / Android"') and presets.contains('export_path="builds/chromebook/FamilyPaintballShowdown-Chromebook.apk"'), "Chromebook output is isolated from Windows packaging")
	_check(presets.contains('package/unique_name="com.vexonastudios.familypaintballshowdown"'), "Chromebook builds use a stable Android application identity")
	_check(presets.contains("architectures/arm64-v8a=true") and presets.contains("architectures/x86_64=true"), "Chromebook builds cover ARM and Intel 64-bit devices")
	_check(presets.contains("permissions/internet=true") and presets.contains("permissions/change_wifi_multicast_state=true"), "Chromebook builds include Internet and LAN discovery permissions")
	_check(bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false)), "Android-compatible textures are imported without changing the Windows export texture format")
	var package_script := FileAccess.get_file_as_string("res://tools/package_chromebook_build.ps1")
	_check(package_script.contains('Chromebook / Android') and package_script.contains("builds\\chromebook"), "Chromebook packaging remains a separate opt-in command")


func _check_menu_presentation() -> void:
	var updater := root.get_node_or_null("UpdateManager")
	if updater == null:
		return
	var menu := MENU_SCENE.instantiate()
	root.add_child(menu)
	await process_frame
	var update_panel := menu.get_node("%UpdatePanel") as PanelContainer
	_check(not update_panel.visible, "Routine and offline update states do not obstruct the LAN menu")
	var settings_panel := menu.get_node("%SettingsPanel") as PaintballSettingsPanel
	settings_panel.open()
	var auto_install_check := settings_panel.get("_update_auto_install_check") as CheckButton
	_check(
		auto_install_check != null and auto_install_check.text.contains("INSTALL"),
		"Updates settings expose an explicit saved automatic-install control"
	)
	settings_panel.close()
	updater.set("available_version", "0.8.6")
	updater.call(&"_set_state", "downloading", "Downloading Family Paintball Showdown 0.8.6...")
	await process_frame
	_check(update_panel.visible, "A background update uses a compact dedicated menu card")
	_check((menu.get_node("%UpdateProgressBar") as ProgressBar).visible, "The update card communicates download progress")
	updater.call(&"_set_state", "ready", "Family Paintball Showdown 0.8.6 is ready. Restart once to install it.")
	await process_frame
	_check((menu.get_node("%UpdateActionButton") as Button).text == "RESTART & UPDATE", "A verified update offers one clear restart action")
	_check((menu.get_node("%QuitButton") as Button).text == "EXIT & UPDATE", "Normal exit can finish an already verified update")
	menu.call(&"_on_update_later_pressed")
	_check(not update_panel.visible and (menu.get_node("%QuitButton") as Button).text == "EXIT GAME", "Later keeps the current build playable without forcing an update")
	updater.call(&"_set_state", "offline", "Update check unavailable. You can keep playing offline.")
	await process_frame
	_check(not update_panel.visible, "An offline update check never blocks local or LAN play")
	menu.queue_free()
	await process_frame


func _check_release_pipeline() -> void:
	var package_script := FileAccess.get_file_as_string("res://tools/package_windows_release.ps1")
	_check(package_script.contains("executableChecksumPath") and package_script.contains("executableHash"), "Packaging creates the EXE checksum required by clients")
	var workflow := FileAccess.get_file_as_string("res://.github/workflows/windows-release.yml")
	_check(workflow.contains("tags:") and workflow.contains("v*"), "Version tags automatically start the Windows release pipeline")
	_check(workflow.contains("run_phase1_tests.ps1") and workflow.contains("run_phase2_tests.ps1") and workflow.contains("run_phase3_tests.ps1"), "A release must pass all three canonical test phases")
	_check(workflow.contains("exeChecksum") and workflow.contains("Checksum mismatch"), "CI validates updater assets before publishing")
	_check(workflow.contains("build_windows_installer.ps1") and workflow.contains("FamilyPaintballShowdown-Setup.exe"), "CI builds and validates one clearly named Windows installer")
	_check(workflow.contains("DOWNLOAD THIS - Windows Installer"), "Release assets clearly identify the one player-facing download")
	_check(not workflow.contains("steps.assets.outputs.zip"), "Public releases do not publish a confusing portable ZIP")
	var installer_build := FileAccess.get_file_as_string("res://tools/build_windows_installer.ps1")
	_check(installer_build.contains("assets\\textures\\icon.ico"), "The Windows installer uses the full multi-resolution game icon")
	_check(workflow.contains("family-paintball-showdown-releases") and workflow.contains("PUBLIC_RELEASES_TOKEN"), "CI publishes a public binaries-only update channel")
	_check(workflow.contains("gh release create") and workflow.contains("--prerelease=false") and workflow.contains("--latest"), "CI publishes a normal latest release rather than a prerelease")


func _next_patch_version(version: String) -> String:
	var stable_version := version.split("-")[0]
	var parts := stable_version.split(".")
	while parts.size() < 3:
		parts.append("0")
	return "%d.%d.%d" % [int(parts[0]), int(parts[1]), int(parts[2]) + 1]


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  PASS: %s" % message)
	else:
		_failures.append(message)
		print("  FAIL: %s" % message)
