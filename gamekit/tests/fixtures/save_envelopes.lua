return {
	legacy_v1 = {
		save_version = 1,
		game_version = "0.1.0",
		slot = "legacy",
		revision = 4,
		saved_at = 1700000000,
		payload = {
			player_name = "Ari",
			score = 125,
			flags = {
				met_guide = true,
			},
		},
	},
	fallback_v1 = {
		save_version = 1,
		game_version = "0.1.0",
		slot = "fallback",
		revision = 1,
		saved_at = 1700000001,
		payload = {
			score = 10,
		},
	},
	corrupt_newest = {
		save_version = 1,
		game_version = "0.1.0",
		slot = "fallback",
		revision = 2,
		saved_at = 1700000002,
		payload = "payload must be a table",
	},
	future_v99 = {
		save_version = 99,
		game_version = "99.0.0",
		slot = "future_fixture",
		revision = 1,
		saved_at = 1700000099,
		payload = {},
	},
}
