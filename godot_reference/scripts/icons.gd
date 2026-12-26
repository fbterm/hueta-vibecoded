class_name CSIcons
extends RefCounted
## Tiny inline-SVG icon library rendered into textures at runtime (no imports needed).
## Icons are white on transparent so they can be tinted with `modulate` when drawn.

static var _cache: Dictionary = {}

const SCALE := 5.0

const ICONS := {
	# --- status icons (24x24) ---
	"cross": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M8.8 2.5 H15.2 V8.8 H21.5 V15.2 H15.2 V21.5 H8.8 V15.2 H2.5 V8.8 H8.8 Z"/></svg>',
	"shield": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M12 1.8 L20.5 4.8 V11.4 C20.5 16.5 17.1 20.5 12 22.4 C6.9 20.5 3.5 16.5 3.5 11.4 V4.8 Z"/></svg>',
	"helmet": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M3.5 13.2 C3.5 7.6 7 3.6 12 3.6 C17 3.6 20.5 7.6 20.5 13.2 L20.5 15.2 L3.5 15.2 Z"/><path fill="#fff" d="M6 16.9 H18 V18.8 C18 19.9 17.2 20.8 16 20.8 H8 C6.8 20.8 6 19.9 6 18.8 Z"/></svg>',
	"skull": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" fill-rule="evenodd" d="M12 2 C7 2 3.5 5.6 3.5 10.2 C3.5 13.2 5.2 15.4 7.5 16.4 L7.5 20 C7.5 21.2 8.3 22 9.5 22 L14.5 22 C15.7 22 16.5 21.2 16.5 20 L16.5 16.4 C18.8 15.4 20.5 13.2 20.5 10.2 C20.5 5.6 17 2 12 2 Z M5.8 11.2 a2.4 2.4 0 1 0 4.8 0 a2.4 2.4 0 1 0 -4.8 0 Z M13.4 11.2 a2.4 2.4 0 1 0 4.8 0 a2.4 2.4 0 1 0 -4.8 0 Z M12 13.4 L10.3 16.5 H13.7 Z M9.8 18 V20.2 H11 V18 Z M13 18 V20.2 H14.2 V18 Z"/></svg>',
	"clock": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><circle cx="12" cy="12" r="8.8" fill="none" stroke="#fff" stroke-width="2.2"/><path d="M12 6.6 V12 L15.9 14.3" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"c4": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect x="2.5" y="8.4" width="19" height="11.2" rx="1.8" fill="#fff"/><rect x="5.5" y="10.8" width="7.5" height="4.2" rx="0.6" fill="#000" fill-opacity="0.6"/><circle cx="7" cy="17.2" r="0.95" fill="#000" fill-opacity="0.6"/><circle cx="9.6" cy="17.2" r="0.95" fill="#000" fill-opacity="0.6"/><circle cx="12.2" cy="17.2" r="0.95" fill="#000" fill-opacity="0.6"/><path d="M16.2 8.4 C16.2 5.4 13.6 4.4 15.6 2.4 M18.6 8.4 C19.2 6 17.2 5.4 19.2 3.6" fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="round"/></svg>',
	"grenade": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><circle cx="11.5" cy="14.8" r="6.2" fill="#fff"/><rect x="9.8" y="5.2" width="3.4" height="4" rx="0.8" fill="#fff"/><rect x="8.4" y="4.6" width="6.2" height="2" rx="0.8" fill="#fff"/><path d="M15 5.6 C17.4 4.4 19.2 6 18.4 8.6" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"/><circle cx="18.7" cy="9.6" r="1.7" fill="none" stroke="#fff" stroke-width="1.4"/></svg>',
	"kevlar": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M8 2 L5 3.5 L2.5 6.5 L4 11 L6 10.5 L6 22 L18 22 L18 10.5 L20 11 L21.5 6.5 L19 3.5 L16 2 L13.5 4.5 L10.5 4.5 Z"/></svg>',
	"ammo": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M3 8 C3 5.8 4.4 3.8 5.5 3.8 C6.6 3.8 8 5.8 8 8 V20.5 H3 Z M9.5 6 C9.5 3.8 10.9 1.8 12 1.8 C13.1 1.8 14.5 3.8 14.5 6 V20.5 H9.5 Z M16 8 C16 5.8 17.4 3.8 18.5 3.8 C19.6 3.8 21 5.8 21 8 V20.5 H16 Z"/></svg>',
	"crosshair": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><circle cx="12" cy="12" r="6.8" fill="none" stroke="#fff" stroke-width="2"/><path d="M12 1.8 V5.6 M12 18.4 V22.2 M1.8 12 H5.6 M18.4 12 H22.2" stroke="#fff" stroke-width="2" stroke-linecap="round"/></svg>',
	"star": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M12 2 L15 8.6 L22.2 9.4 L16.8 14.2 L18.4 21.4 L12 17.7 L5.6 21.4 L7.2 14.2 L1.8 9.4 L9 8.6 Z"/></svg>',
	"check": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M4 12.6 L9.6 18 L20 5.6" fill="none" stroke="#fff" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/></svg>',
	"play": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M7 4 L20 12 L7 20 Z"/></svg>',
	"restart": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M5.6 7.2 A8 8 0 1 1 4.4 15.6" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/><path fill="#fff" d="M3.2 3.2 L11 4.2 L6 9.6 Z"/></svg>',
	"home": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M12 2.4 L22 11 H19 V21 H14 V15 H10 V21 H5 V11 H2 Z"/></svg>',
	"power": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 2.2 V10.8" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round"/><path d="M6.8 5.6 A8.2 8.2 0 1 0 17.2 5.6" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round"/></svg>',
	"pause": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect x="5.5" y="3.5" width="4.6" height="17" rx="1.2" fill="#fff"/><rect x="13.9" y="3.5" width="4.6" height="17" rx="1.2" fill="#fff"/></svg>',
	"list": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect x="3.5" y="5" width="17" height="2.7" rx="1.2" fill="#fff"/><rect x="3.5" y="10.65" width="17" height="2.7" rx="1.2" fill="#fff"/><rect x="3.5" y="16.3" width="17" height="2.7" rx="1.2" fill="#fff"/></svg>',
	"arrow_up": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M12 3 L21 13 H15 V21 H9 V13 H3 Z"/></svg>',
	"arrow_down": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M12 21 L3 11 H9 V3 H15 V11 H21 Z"/></svg>',
	"swap": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M4 8.5 H17.5" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/><path fill="#fff" d="M17.5 4.2 L22 8.5 L17.5 12.8 Z"/><path d="M20 15.5 H6.5" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/><path fill="#fff" d="M6.5 11.2 L2 15.5 L6.5 19.8 Z"/></svg>',
	"close": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M5.5 5.5 L18.5 18.5 M18.5 5.5 L5.5 18.5" fill="none" stroke="#fff" stroke-width="2.8" stroke-linecap="round"/></svg>',
	"gear": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M10.3 1.8 H13.7 L14.3 4.5 C14.9 4.7 15.5 5 16 5.4 L18.6 4.4 L20.3 7.4 L18.3 9.3 C18.4 9.9 18.4 10.5 18.4 11.1 C18.4 11.6 18.4 12.2 18.3 12.8 L20.3 14.7 L18.6 17.7 L16 16.7 C15.5 17.1 14.9 17.4 14.3 17.6 L13.7 20.3 H10.3 L9.7 17.6 C9.1 17.4 8.5 17.1 8 16.7 L5.4 17.7 L3.7 14.7 L5.7 12.8 C5.6 12.2 5.6 11.6 5.6 11.1 C5.6 10.5 5.6 9.9 5.7 9.3 L3.7 7.4 L5.4 4.4 L8 5.4 C8.5 5 9.1 4.7 9.7 4.5 Z M12 8.1 A3 3 0 1 0 12.01 8.1 Z" fill-rule="evenodd"/></svg>',
	"minus": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect x="4" y="10.6" width="16" height="2.8" rx="1.4" fill="#fff"/></svg>',
	"plus": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#fff" d="M10.6 4 H13.4 V10.6 H20 V13.4 H13.4 V20 H10.6 V13.4 H4 V10.6 H10.6 Z"/></svg>',
	# --- weapons (64x32, muzzle to the right) ---
	"ak47": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><path d="M1 14 L11 12 L12 12 L12 20 L3 23 Z"/><rect x="11" y="12" width="27" height="7" rx="1"/><path d="M16 19 L22 19 L20.5 27.5 L14.5 27.5 Z"/><path d="M26 19 L35 19 Q36.5 25 32.5 29.5 L27.5 29.5 Q30 25 26 19 Z"/><rect x="37" y="12.5" width="13" height="5.5" rx="1.5"/><rect x="37" y="10" width="11" height="2"/><rect x="49" y="13.8" width="13" height="2.4"/><path d="M55 13.8 L56.5 8.8 L59 8.8 L59 13.8 Z"/><rect x="35" y="9.4" width="4" height="3.2"/><rect x="60" y="12.8" width="3.5" height="4.4"/></g></svg>',
	"m4": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><path d="M1 13 L12 11.5 L13 11.5 L13 19.5 L4 22 L2 19 Z"/><rect x="12" y="12" width="24" height="7" rx="1"/><path d="M17 19 L22 19 L20.5 27 L15 27 Z"/><path d="M27 19 L34 19 L33 29 L26.5 29 Z"/><rect x="35" y="11.5" width="15" height="6.5" rx="2.2"/><rect x="20" y="9.2" width="17" height="2.2" rx="1"/><rect x="22" y="7.6" width="3" height="1.8"/><rect x="48" y="13.6" width="14" height="3" rx="1"/><path d="M48 13.8 L49.5 9.4 L51.5 9.4 L51.5 13.8 Z"/></g></svg>',
	"awp": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><path d="M1 17 L8 13.5 L22 13 L22 20 L13 21 L10 27.5 L4 27.5 L6.5 20 L1 20 Z"/><rect x="21" y="12.5" width="21" height="6.5" rx="1"/><rect x="24" y="6.8" width="19" height="3.6" rx="1.8"/><rect x="43" y="5.4" width="7" height="6.4" rx="1.6"/><rect x="19" y="6.8" width="5" height="4" rx="1.2"/><rect x="28" y="10.2" width="2.4" height="2.6"/><rect x="37" y="10.2" width="2.4" height="2.6"/><path d="M18 19 L23 19 L21.5 26 L15.5 26 Z"/><rect x="28" y="19" width="7" height="3.6" rx="0.8"/><rect x="41" y="14" width="19" height="2.2"/><rect x="59" y="13" width="4" height="4.2" rx="0.8"/><rect x="46" y="15.6" width="6" height="1.4"/></g></svg>',
	"mp9": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><path d="M3 13 L13 13 L13 19 L8 19 L6 22 L3 22 Z"/><rect x="12" y="10.5" width="28" height="8.5" rx="1.5"/><rect x="15" y="8.4" width="20" height="2" rx="0.8"/><rect x="38" y="8.6" width="2.2" height="2"/><path d="M20 19 L26 19 L24.5 28.5 L18.5 28.5 Z"/><path d="M18.6 24 L24.2 24 L23.2 31.5 L17.6 31.5 Z"/><rect x="40" y="12.5" width="9" height="3.4" rx="0.8"/><path d="M31 19 L36 19 L34.5 25 L30 25 Z"/></g></svg>',
	"usp": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><rect x="14" y="9.5" width="27" height="5.5" rx="1.2"/><path d="M16 15 L31 15 L29 29.5 L20 29.5 Z"/><rect x="31" y="17.5" width="6" height="1.8" rx="0.6"/><rect x="35.4" y="17.5" width="1.8" height="5" rx="0.6"/><rect x="41" y="10.2" width="22" height="4.2" rx="1.4"/><rect x="16" y="8.2" width="2.4" height="1.4"/><rect x="38" y="8.4" width="2" height="1.2"/><path d="M13 11 L15.5 11 L15.5 13.5 L12 13.5 Z"/></g></svg>',
	"glock": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><rect x="16" y="9.5" width="28" height="6" rx="1.2"/><path d="M19 15.5 L34 15.5 L31 30 L21.5 30 Z"/><rect x="34" y="17.4" width="7" height="1.8" rx="0.6"/><rect x="39.2" y="17.4" width="1.8" height="5" rx="0.6"/><rect x="44" y="11.5" width="2.5" height="2.6"/><rect x="17.5" y="8.4" width="2.4" height="1.2"/></g></svg>',
	"deagle": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><rect x="14" y="8.8" width="36" height="7" rx="1.4"/><rect x="48" y="10.2" width="5" height="2.2" rx="0.6"/><path d="M19 15.8 L33 15.8 L28.5 30 L18 30 Z"/><rect x="33" y="17.6" width="7" height="2" rx="0.6"/><rect x="38.6" y="17.6" width="2" height="5.4" rx="0.6"/><path d="M12 10.5 L14.5 10.5 L14.5 13 L11 13 Z"/><rect x="18" y="7.6" width="3" height="1.4"/></g></svg>',
	"knife": '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 32"><g fill="#fff"><path d="M27 13 L59 7.5 L62 10 L57.5 16.5 L29 18.5 Z"/><rect x="23.5" y="10.5" width="3.5" height="11" rx="1.2"/><path d="M5 15.5 L23.5 13.5 L23.5 20 L7 22.5 C5 21.5 4.5 17 5 15.5 Z"/></g></svg>',
}

const WEAPON_ALIASES := {
	"primary": "ak47", "secondary": "usp", "c4": "c4", "bomb": "c4",
	"ak-47": "ak47", "m4a1-s": "m4", "glock-18": "glock", "desert eagle": "deagle",
	"usp-s": "usp", "he grenade": "grenade", "he": "grenade", "vest": "kevlar",
	"kevlar + helmet": "helmet", "helmet": "helmet", "kevlar": "kevlar",
	"awp": "awp", "mp9": "mp9", "knife": "knife", "usp": "usp", "glock": "glock",
	"deagle": "deagle", "ak47": "ak47", "m4": "m4",
}

static func icon(icon_name: String) -> Texture2D:
	var key := icon_name.to_lower()
	if WEAPON_ALIASES.has(key):
		key = WEAPON_ALIASES[key]
	if _cache.has(key):
		return _cache[key]
	if not ICONS.has(key):
		key = "cross"
	if _cache.has(key):
		return _cache[key]
	var img := Image.new()
	var err := img.load_svg_from_string(ICONS[key], SCALE)
	if err != OK:
		key = "cross"
		err = img.load_svg_from_string(ICONS[key], SCALE)
		if err != OK:
			return null
	img.generate_mipmaps()
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func weapon_icon_key(id: String) -> String:
	var k := id.to_lower()
	if WEAPON_ALIASES.has(k):
		return WEAPON_ALIASES[k]
	return "knife"
