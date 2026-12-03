class_name JobIds
extends RefCounted


const MANAGER_PREFIX := "MGR-"
const EPISODE_PREFIX := "JOB-"


static func manager_id() -> String:
	var row := PLDatabase.row(
		"SELECT COALESCE(MAX(CAST(SUBSTR(manager_id, 5) AS INTEGER)), 0) AS n FROM manager "
		+ "WHERE manager_id LIKE 'MGR-%';")
	return "%s%06d" % [MANAGER_PREFIX, int(row.get("n", 0)) + 1]


static func episode_id() -> String:
	var row := PLDatabase.row(
		"SELECT COALESCE(MAX(CAST(SUBSTR(id, 5) AS INTEGER)), 0) AS n FROM job_episode "
		+ "WHERE id LIKE 'JOB-%';")
	return "%s%06d" % [EPISODE_PREFIX, int(row.get("n", 0)) + 1]


static func mix(key: String, salt: int = 1) -> int:
	return MarketSeed.mix(save_seed(), "jobs|" + key, salt)


static func unit(key: String, salt: int = 1) -> float:
	return float(mix(key, salt) % 1000) / 1000.0


static func save_seed() -> int:
	if LeagueSave.current == null:
		return 0
	return absi(int(str(LeagueSave.current.meta.get("seed", "0"))))
