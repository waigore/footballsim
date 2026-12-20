class_name AttrRoles
extends RefCounted


const ROLE_FAMILY := {
	"GK": "GK",
	"RB": "FB", "LB": "FB", "RWB": "FB", "LWB": "FB",
	"RCB": "CB", "CB": "CB", "LCB": "CB",
	"RDM": "PIVOT", "LDM": "PIVOT", "CDM": "PIVOT", "CM": "PIVOT",
	"RW": "WING", "LW": "WING", "RM": "WING", "LM": "WING",
	"CAM": "CAM", "ST": "ST",
}


static func is_defender(role: String) -> bool:
	return role in ["RB", "LB", "CB", "RCB", "LCB", "RWB", "LWB"]


static func is_mid(role: String) -> bool:
	return role in ["CDM", "RDM", "LDM", "CM", "RM", "LM", "CAM"]


static func is_forward(role: String) -> bool:
	return role in ["RW", "LW", "ST", "CF"]


static func is_wide(role: String) -> bool:
	return role in ["RB", "LB", "RWB", "LWB", "RW", "LW", "RM", "LM"]


static func is_gk(role: String) -> bool:
	return role == "GK"


static func role_family(role: String) -> String:
	return str(ROLE_FAMILY.get(role, role))


static func role_push(role: String) -> float:
	match role:
		"ST":
			return 1.0
		"RW", "LW":
			return 0.8
		"CAM":
			return 0.7
		"CM", "RDM", "LDM", "CDM":
			return 0.35
		"RB", "LB":
			return 0.3
		"CB", "RCB", "LCB":
			return 0.05
	return 0.3
