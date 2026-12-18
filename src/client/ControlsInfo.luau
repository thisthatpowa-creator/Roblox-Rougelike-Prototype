-- The controls, written once. The main menu and the in-game list both show this table,
-- so a rebound key only needs changing here (and in Controller's BINDINGS).

return {
	{ "LMB / Enter", "Attack (dash to enemies *) / Use command" },
	{ "Wheel / Up, Down", "Move menu cursor" },
	{ "Backspace", "Close spell or item list" },
	{ "1  2  3  4", "Spell shortcuts *" },
	{ "Space", "Jump / Double jump * / Hold: Glide *" },
	{ "Q", "Dodge roll / Air dash *" },
	{ "F", "Guard (time it to parry) *" },
	{ "Z  /  X", "Lance strike * / Scythe sweep *" },
	{ "R", "Lock on" },
	{ "I / O", "Zoom camera" },
	{ "E", "Open a chest / Talk at a shop or stand" },
	{ "M", "Main menu" },
	{ "H", "Show or hide the in-game list" },
	{ "*", "Needs its item equipped" },
}
