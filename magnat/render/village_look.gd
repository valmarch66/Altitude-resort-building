class_name VillageLook
extends RefCounted
## Architecture propre à chaque territoire : modèles (tools/blender/villages.py) et teintes. Arcelles garde le kit d'origine.

## Territoire -> famille de modèles.
const FAMILY: Array[String] = ["", "sol", "val", "forge", "bois", "cime"]
const KINDS: Dictionary = {"chalet": "chalet", "chalet_luxe": "chalet", "ferme": "chalet", "boutique": "boutique", "commerce": "boutique", "immeuble3": "immeuble3",
	"immeuble": "immeuble", "residence": "hotel", "hotel": "hotel"}
const FIRST_ROW: int = 53          ## quatre lignes de teintes par famille, à la suite de CivicLook
const FACES: int = 4
const L_BRICK: int = 12            ## matières dessinées par le shader : brique, zinc à joints debout
const L_ZINC: int = 13

## Même forme que KitLook.MODELS : largeur, profondeur, étages, sorties de cheminée (relevées par build_all.py).
const MODELS: Dictionary = {
	"sol_chalet": [10.6, 11.0, 2, [Vector3(2.1, 9.0, -1.8)]], "sol_boutique": [14.6, 10.6, 1, [Vector3(-3.5, 7.4, -2.1), Vector3(3.5, 7.4, -2.1)]],
	"sol_immeuble3": [17.6, 11.8, 3, [Vector3(-4.2, 12.6, -2.4), Vector3(4.2, 12.6, -2.4)]], "sol_immeuble": [15.5, 11.5, 4, [Vector3(-3.7, 15.1, -2.3), Vector3(3.7, 15.1, -2.3)]],
	"sol_hotel": [20.6, 14.0, 4, [Vector3(-4.9, 15.8, -2.8), Vector3(4.9, 15.8, -2.8)]],
	"val_chalet": [10.4, 10.4, 2, [Vector3(-2.6, 11.1, -2.4), Vector3(2.6, 11.1, -2.4)]], "val_boutique": [14.6, 10.6, 1, [Vector3(-4.1, 8.5, -2.3), Vector3(4.1, 8.5, -2.3)]],
	"val_immeuble3": [17.6, 11.8, 3, [Vector3(-4.9, 14.9, -2.6), Vector3(4.9, 14.9, -2.6)]], "val_immeuble": [15.5, 11.5, 4, [Vector3(-4.3, 17.8, -2.5), Vector3(4.3, 17.8, -2.5)]],
	"val_hotel": [20.6, 14.0, 4, [Vector3(-5.8, 17.8, -3.1), Vector3(5.8, 17.8, -3.1)]],
	"forge_chalet": [9.4, 10.6, 2, [Vector3(2.4, 10.3, -2.0), Vector3(-2.4, 10.3, -2.0)]], "forge_boutique": [14.6, 10.6, 1, []],
	"forge_immeuble3": [17.6, 11.8, 3, [Vector3(-7.6, 16.2, -7.0)]], "forge_immeuble": [15.5, 11.5, 4, [Vector3(-6.5, 19.0, -6.8)]], "forge_hotel": [20.6, 14.0, 4, [Vector3(-9.1, 19.0, -8.1)]],
	"bois_chalet": [9.6, 11.0, 2, [Vector3(2.4, 9.2, -1.5)]], "bois_boutique": [14.6, 10.6, 1, [Vector3(-3.9, 10.6, -1.2), Vector3(3.9, 10.6, -1.2)]],
	"bois_immeuble3": [17.6, 11.8, 3, [Vector3(-4.8, 13.9, -1.2), Vector3(4.8, 13.9, -1.2)]], "bois_immeuble": [15.5, 11.5, 4, [Vector3(-4.2, 16.5, -1.2), Vector3(4.2, 16.5, -1.2)]],
	"bois_hotel": [20.6, 14.0, 4, [Vector3(-5.6, 17.7, -1.2), Vector3(5.6, 17.7, -1.2)]],
	"cime_chalet": [10.8, 10.8, 2, [Vector3(-0.4, 9.8, -1.3)]], "cime_boutique": [14.6, 10.6, 1, [Vector3(-0.9, 8.1, -1.3)]], "cime_immeuble3": [17.6, 11.8, 3, [Vector3(-1.4, 14.0, -1.4)]],
	"cime_immeuble": [15.5, 11.5, 4, [Vector3(-1.1, 17.0, -1.4)]], "cime_hotel": [20.6, 14.0, 4, [Vector3(-1.8, 17.0, -1.7)]],
}

## Teintes : quatre façades par famille (crépi ou brique, bois ou rondins, volets, fleurs et stores), puis ce qui est commun à la famille.
const FACADES: Dictionary = {
	"sol": [["f4e8d2", "c79357", "2f6f9f", "d8452f"], ["f0dcb8", "b8834b", "d39a2c", "e0709a"], ["f6ede0", "d0a066", "3f8a5f", "e2542f"], ["efd9c2", "bd8a56", "c4503a", "f0a92c"]],
	"val": [["f1dca6", "9c7a55", "4f7a6a", "2f5f86"], ["ecbfa9", "9c7a55", "f3ecdf", "9c3a44"], ["bcd2d6", "8f7156", "f1ebdc", "3b6f7a"], ["d3dcb6", "9c7a55", "5b6f4e", "c98a2e"]],
	"forge": [["a55a42", "7f6a55", "39525c", "d08a1c"], ["8a4a3c", "7f6a55", "4a5a4e", "b8452f"], ["b9704f", "8c7258", "2f4552", "3f7f8c"], ["7a5148", "7f6a55", "6a5038", "d9a53a"]],
	"bois": [["d8cdb8", "7b5638", "56743f", "b8452f"], ["d8cdb8", "654632", "8c3a26", "d6a23a"], ["d8cdb8", "8a6442", "3f5f56", "c2602f"], ["d8cdb8", "5a4334", "a37a34", "8fa85a"]],
	"cime": [["d9d2c6", "4a3f39", "2c2b2b", "4a4642"], ["d9d2c6", "9a8a76", "2c2b2b", "4a4642"], ["d9d2c6", "5e4b3e", "2c2b2b", "7a3a34"], ["d9d2c6", "3b3836", "2c2b2b", "5a5f52"]],
}
const COMMON: Dictionary = {
	"sol": {"beam": "8f6238", "rail": "c08a50", "stone": "cbbfa9", "frame": "fbf4e6", "roof": "8a6a4c", "door": "8a5a34", "ground": "ded2bd"},
	"val": {"beam": "8a7660", "rail": "e9e0cf", "stone": "d6cab4", "frame": "fbf7ee", "roof": "6d7f94", "door": "4a3428", "ground": "f4eddf", "metal": "23262b", "chrome": "9a8f7a"},
	"forge": {"beam": "4d4a47", "rail": "8f979c", "stone": "a39d95", "frame": "d9d6cf", "roof": "8b949b", "door": "39606a", "ground": "cfc6b6", "metal": "2d353b", "board": "2d353b"},
	"bois": {"beam": "5d4330", "rail": "8a6440", "stone": "9c9a8c", "frame": "e6d8bc", "roof": "6b7356", "door": "4a5f38", "ground": "b5ab98"},
	"cime": {"beam": "c08d58", "rail": "a57a4e", "stone": "7d7973", "frame": "33312f", "roof": "646b70", "door": "8a5a34", "ground": "cfc8bc", "metal": "26282a", "board": "26282a", "chrome": "c9ccd0", "ice": "a9c4cf"},
}
const SHEET: Dictionary = {"sol": {}, "val": {"roof": KitMesh.L_SLATE}, "forge": {"plaster": L_BRICK, "roof": L_ZINC}, "bois": {"siding": KitMesh.L_BEAM}, "cime": {"roof": L_ZINC}}


static func family() -> String:
	return FAMILY[clampi(City.place, 0, FAMILY.size() - 1)]


## Modèle du territoire affiché pour un modèle du kit d'origine ; inchangé à Arcelles ou s'il n'a pas de version locale.
static func local(model: String) -> String:
	var fam: String = family()
	return model if fam == "" or not KINDS.has(model) else fam + "_" + String(KINDS[model])


static func dims(model: String) -> Array:
	return (MODELS[model] if MODELS.has(model) else KitLook.MODELS[model]) as Array


static func is_house(model: String) -> bool:
	return model.ends_with("chalet") or model in ["chalet_luxe", "ferme"]


static func row(face: int) -> int:
	return FIRST_ROW + (maxi(FAMILY.find(family()), 1) - 1) * FACES + face % FACES


static func palette(i: int) -> Dictionary:
	var fam: String = FAMILY[1 + int(float(i) / float(FACES))]
	var f: Array = (FACADES[fam] as Array)[i % FACES]
	var sheet: Dictionary = SHEET[fam]
	var hue: Dictionary = (COMMON[fam] as Dictionary).duplicate()
	hue.merge({"plaster": f[0], "siding": f[1], "shutter": f[2], "fabric_a": f[3], "foliage": "6f9160"})
	var out: Dictionary = {}
	for slot: String in hue:
		var base: Array = KitMesh.BASE[slot]
		out[slot] = [int(sheet.get(slot, base[0])), base[1], Color(String(hue[slot]))]
	return out
