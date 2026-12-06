#!/usr/bin/env python3
"""
Builds the official Relate (.rl) knowledge graph for RelateVerify from real
public datasets:
  1. SlaveVoyages Trans-Atlantic Slave Trade Database (TASTDB 2020) — 36,108 voyages
  2. SlaveVoyages Port Coordinates Catalog — 971 ports with WGS-84 coordinates
  3. African Names Database (Liberated Africans / Courts of Mixed Commission) — 67,460 named individuals
  4. SlaveVoyages SPSS Codebook 2019 — methodological sections + 274 variable definitions
  5. Documented first-person narratives & abolitionist court records (clearly tagged isCurated=true)

Runs `relate import` into a native Relate .rl bundle and builds FULLTEXT, RANGE,
and WGS-84 POINT indexes inside the engine.
"""
import csv
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys


def slug_id(prefix: str, text: str) -> str:
    norm = re.sub(r"\s+", " ", text.strip().lower())
    h = hashlib.sha1(norm.encode("utf-8")).hexdigest()[:12]
    return f"{prefix}_{h}"


def clean_str(val) -> str:
    if val is None:
        return ""
    s = str(val).strip()
    if s.lower() in ("nan", "none", "null"):
        return ""
    return s.replace("\r", " ").replace("\n", " ").strip()


def clean_int_str(val) -> str:
    s = clean_str(val)
    if not s:
        return ""
    try:
        return str(int(round(float(s))))
    except Exception:
        return ""


def clean_float_str(val) -> str:
    s = clean_str(val)
    if not s:
        return ""
    try:
        return f"{float(s):.6g}"
    except Exception:
        return ""


def clean_bool_str(val) -> str:
    s = clean_str(val).lower()
    if s in ("true", "1", "1.0", "yes"):
        return "true"
    if s in ("false", "0", "0.0", "no"):
        return "false"
    return ""


def normalize_gender(sexage: str) -> str:
    s = clean_str(sexage).lower()
    if s in ("man", "male", "men"):
        return "male"
    if s in ("woman", "female", "women"):
        return "female"
    if s in ("boy", "boys"):
        return "boy"
    if s in ("girl", "girls"):
        return "girl"
    return s


# Fallback coordinates for broad regional port labels in TASTDB when exact port is unspecified
REGION_FALLBACK_COORDS = {
    "africa., port unspecified": (2.5, 6.0),
    "west central africa and st. helena, port unspecified": (-8.84, 13.23),
    "gold coast, port unspecified": (5.10, -1.25),
    "bight of benin, port unspecified": (6.36, 2.08),
    "bight of biafra and gulf of guinea islands, port unspecified": (4.45, 7.17),
    "senegambia and offshore atlantic, port unspecified": (14.67, -17.40),
    "sierra leone, port unspecified": (8.48, -13.23),
    "windward coast, port unspecified": (5.30, -4.00),
    "southeast africa and indian ocean islands, port unspecified": (-15.04, 40.73),
    "bahia, port unspecified": (-12.97, -38.51),
    "pernambuco, port unspecified": (-8.05, -34.88),
    "southeast brazil, port unspecified": (-22.90, -43.17),
    "brazil, port unspecified": (-12.97, -38.51),
    "jamaica, port unspecified": (17.97, -76.79),
    "saint-domingue, port unspecified": (19.76, -72.20),
    "cuba, port unspecified": (23.13, -82.38),
    "martinique, port unspecified": (14.60, -61.07),
    "guadeloupe, port unspecified": (16.24, -61.53),
    "barbados, port unspecified": (13.10, -59.62),
    "suriname, port unspecified": (5.83, -55.17),
    "spanish caribbean, unspecified": (18.47, -69.90),
    "spanish circum-caribbean,unspecified": (10.40, -75.50),
    "british leeward islands, port unspecified": (17.12, -61.85),
    "whydah": (6.36, 2.08),
    "ouidah": (6.36, 2.08),
    "cap français": (19.76, -72.20),
    "cap-français": (19.76, -72.20),
    "st. paul de loanda": (-8.84, 13.23),
    "luanda": (-8.84, 13.23),
    "havana": (23.13, -82.38),
    "kingston": (17.97, -76.79),
    "freetown": (8.484, -13.234),
    "charleston": (32.78, -79.93),
    "mobile": (30.69, -88.04),
    "nantes": (47.22, -1.55),
    "liverpool": (53.40, -2.99),
    "london": (51.51, -0.09),
    "bristol": (51.45, -2.59),
    "bordeaux": (44.84, -0.58),
    "la rochelle": (46.16, -1.15),
    "lisbon": (38.72, -9.14),
    "rio de janeiro": (-22.90, -43.17),
    "bahia": (-12.97, -38.51),
    "recife": (-8.05, -34.88),
    "malembo": (-5.33, 12.20),
    "cabinda": (-5.55, 12.20),
    "bonny": (4.45, 7.17),
    "calabar": (4.95, 8.32),
    "elmina": (5.08, -1.35),
    "cape coast castle": (5.10, -1.24),
    "gorée": (14.67, -17.40),
}

ALIAS_HINTS = {
    "whydah": "Ouidah;Juda;Ajuda;Fida;Bénin",
    "cap français": "Cap-Français;Le Cap;Cap-Haïtien;Saint-Domingue;Haïti",
    "st. paul de loanda": "Luanda;São Paulo de Luanda;Angola",
    "havana": "La Havane;San Cristóbal de La Habana;Cuba",
    "bahia, port unspecified": "Salvador da Bahia;Bahia;São Salvador;Brésil",
    "charleston": "Charles Town;South Carolina",
    "gorée": "Île de Gorée;Goeree;Sénégal",
    "bonny": "Ibani;Grand Bonny;Bight of Biafra;Nigeria",
    "elmina": "São Jorge da Mina;Mina;Gold Coast;Ghana",
}


def main():
    tastdb_dir = sys.argv[1] if len(sys.argv) > 1 else "desktop/assets/data/slavevoyages-2020-converti"
    out_rl = sys.argv[2] if len(sys.argv) > 2 else "data/slavery_archives.rl"
    work_dir = "data/relate_import_csv"

    libelles_csv = os.path.join(tastdb_dir, "tastdb-exp-2020-libelles.csv")
    codes_csv = os.path.join(tastdb_dir, "tastdb-exp-2020.csv")
    dict_csv = os.path.join(tastdb_dir, "dictionnaire-variables.csv")
    ports_csv = "data/slave-voyages-ports.csv"
    african_names_csv = "data/AfricanNamesDatabase.csv"
    if not os.path.exists(african_names_csv):
        # The same file is kept with the archived SlaveVoyages downloads.
        african_names_csv = "data/source_archive/slavevoyages/AfricanNamesDatabase.csv"
    codebook_json = "data/codebook_2019_sections.json"

    # The two TASTDB tables are CSV conversions of the SPSS release (one with
    # value labels, one with numeric codes). They are not kept in the
    # repository, so say which files are expected rather than fail on open().
    missing = [path for path in (libelles_csv, codes_csv) if not os.path.exists(path)]
    if missing:
        sys.exit(
            "build_relate_store.py: missing TASTDB input file(s):\n"
            + "".join(f"  {path}\n" for path in missing)
            + "These are CSV conversions of the TASTDB download "
            "(https://legacy.slavevoyages.org/voyage/downloads):\n"
            "  tastdb-exp-2020-libelles.csv  values exported with their SPSS labels\n"
            "  tastdb-exp-2020.csv           values exported as numeric codes\n"
            "  dictionnaire-variables.csv    optional: variable, libelle\n"
            "Pass their folder as the first argument, or TASTDB_DIR=... to `make build-store`.\n"
            "The committed data/slavery_archives.rl was built from them; it does not need rebuilding to run the app."
        )
    os.makedirs(work_dir, exist_ok=True)

    # 0. Load port coordinates catalog
    port_coords_by_name = {}
    port_coords_by_code = {}
    if os.path.exists(ports_csv):
        with open(ports_csv, "r", encoding="utf-8-sig", newline="") as f:
            for r in csv.DictReader(f):
                pname = clean_str(r.get("port", ""))
                pcode = clean_str(r.get("port_id", ""))
                preg = clean_str(r.get("region", ""))
                try:
                    lat = float(r.get("lat") or 0)
                    lon = float(r.get("long") or 0)
                except Exception:
                    lat, lon = 0.0, 0.0
                if pname and (lat != 0.0 or lon != 0.0):
                    port_coords_by_name[pname.lower()] = (lat, lon, pcode, preg)
                    if pcode:
                        port_coords_by_code[pcode] = (lat, lon, pname, preg)
    print(f"Loaded {len(port_coords_by_name)} geocoded ports from {ports_csv}")

    # 1. Load variable dictionary
    variables_rows = []
    if os.path.exists(dict_csv):
        with open(dict_csv, "r", encoding="utf-8-sig", newline="") as f:
            for row in csv.DictReader(f):
                code = clean_str(row.get("variable", ""))
                label = clean_str(row.get("libelle", ""))
                if code:
                    variables_rows.append((code, label))

    # 2. Load raw SPSS numeric codes
    raw_codes_by_vid = {}
    code_cols = [
        "NATINIMP", "NATIONAL", "PORTDEP", "PTDEPIMP", "MJBYPTIMP",
        "MAJBYIMP", "MAJBYIMP1", "MJSLPTIMP", "MJSELIMP", "MJSELIMP1",
        "DEPTREGIMP", "DEPTREGIMP1", "RETRNREG", "RETRNREG1",
    ]
    with open(codes_csv, "r", encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            vid = clean_int_str(r.get("VOYAGEID", ""))
            if vid:
                raw_codes_by_vid[vid] = {c: clean_int_str(r.get(c, "")) for c in code_cols}

    vessels = {}
    captains = {}
    owners = {}
    places = {}
    place_by_lower = {}
    regions = {}
    broad_regions = {}
    nations = {}
    sources = {}
    source_by_lower = {}
    outcomes = {}
    resistances = {}
    persons = {}

    rel_vessel_voyage = []
    rel_captain_voyage = []
    rel_owner_voyage = []
    rel_voyage_nation = []
    rel_voyage_departed = []
    rel_voyage_intended_emb = []
    rel_voyage_embarked = []
    rel_voyage_intended_dis = []
    rel_voyage_disembarked = []
    rel_voyage_returned = []
    rel_vessel_constructed = set()
    rel_vessel_registered = set()
    rel_place_region = set()
    rel_region_broad = set()
    rel_voyage_source = []
    rel_voyage_outcome = []
    rel_voyage_resistance = []
    rel_person_voyage = []
    rel_person_embarked = []
    rel_person_disembarked = []
    rel_person_source = []

    def resolve_coords(name: str, spss_code: str):
        low = name.lower()
        if spss_code and spss_code in port_coords_by_code:
            lat, lon, _, _ = port_coords_by_code[spss_code]
            return lat, lon
        if low in port_coords_by_name:
            lat, lon, _, _ = port_coords_by_name[low]
            return lat, lon
        if low in REGION_FALLBACK_COORDS:
            return REGION_FALLBACK_COORDS[low]
        for k, (lat, lon) in REGION_FALLBACK_COORDS.items():
            if k in low or low in k:
                return lat, lon
        return None, None

    def add_place(name: str, role: str, spss_code: str = "") -> str:
        n = clean_str(name)
        if not n:
            return ""
        low = n.lower()
        if low in place_by_lower:
            pid = place_by_lower[low]
            places[pid]["roles"].add(role)
            if spss_code and not places[pid]["spssCode"]:
                places[pid]["spssCode"] = spss_code
                if places[pid]["lat"] == "":
                    lat, lon = resolve_coords(n, spss_code)
                    if lat is not None:
                        places[pid]["lat"] = f"{lat:.5f}"
                        places[pid]["lon"] = f"{lon:.5f}"
            return pid
        pid = slug_id("pl", n)
        lat, lon = resolve_coords(n, spss_code)
        aliases = ALIAS_HINTS.get(low, "")
        places[pid] = {
            "id": pid,
            "name": n,
            "spssCode": spss_code,
            "roles": {role},
            "lat": f"{lat:.5f}" if lat is not None else "",
            "lon": f"{lon:.5f}" if lon is not None else "",
            "aliases": aliases,
        }
        place_by_lower[low] = pid
        return pid

    def add_region(name: str, spss_code: str = "") -> str:
        n = clean_str(name)
        if not n:
            return ""
        rid = slug_id("reg", n)
        if rid not in regions:
            regions[rid] = {"id": rid, "name": n, "spssCode": spss_code}
        elif spss_code and not regions[rid]["spssCode"]:
            regions[rid]["spssCode"] = spss_code
        return rid

    def add_broad_region(name: str, spss_code: str = "") -> str:
        n = clean_str(name)
        if not n:
            return ""
        bid = slug_id("breg", n)
        if bid not in broad_regions:
            broad_regions[bid] = {"id": bid, "name": n, "spssCode": spss_code}
        elif spss_code and not broad_regions[bid]["spssCode"]:
            broad_regions[bid]["spssCode"] = spss_code
        return bid

    def add_nation(name: str, spss_code: str = "") -> str:
        n = clean_str(name)
        if not n:
            return ""
        nid = slug_id("nat", n)
        if nid not in nations:
            nations[nid] = {"id": nid, "name": n, "spssCode": spss_code, "count": 0}
        nations[nid]["count"] += 1
        if spss_code and not nations[nid]["spssCode"]:
            nations[nid]["spssCode"] = spss_code
        return nid

    def add_source(citation: str, source_db: str = "SlaveVoyages_TASTDB", perspective: str = "colonial_register", title: str = "", content: str = "", year: str = "", is_curated: str = "false") -> str:
        c = clean_str(citation)
        if not c:
            return ""
        low = c.lower()
        if low in source_by_lower:
            sid = source_by_lower[low]
            sources[sid]["count"] += 1
            return sid
        sid = slug_id("src", c)
        sources[sid] = {
            "id": sid,
            "citation": c,
            "sourceDb": source_db,
            "perspective": perspective,
            "title": title or f"Archival reference {c}",
            "content": content or f"Primary archival source cited in {source_db}: {c}",
            "year": year,
            "isCurated": is_curated,
            "count": 1,
        }
        source_by_lower[low] = sid
        return sid

    int_cols = {
        "YEARDEP", "YEARAF", "YEARAM", "YEAR5", "YEAR10", "YEAR25", "YEAR100",
        "YRCONS", "YRREG", "GUNS", "CREW", "CREW1", "CREW3", "CREWDIED",
        "SLAXIMP", "SLAMIMP", "SLAARRIV", "SLADAFRI", "SLADAMER", "SLADVOY",
        "TSLAVESD", "TSLAVESP", "TSLMTIMP", "SLAS32", "SLAS36", "SLAS39",
        "NCAR13", "NCAR15", "NCAR17", "SLINTEND", "VYMRTIMP", "VOY1IMP", "VOY2IMP", "VOYAGE",
    }
    float_cols = {"TONNAGE", "TONMOD", "VYMRTRAT", "JAMCASPR", "MENRAT7", "WOMRAT7", "BOYRAT7", "GIRLRAT7", "MALRAT7", "CHILRAT7"}
    keep_str_cols = {
        "SHIPNAME", "NATIONAL", "NATINIMP", "RIG", "PLACCONS", "CONSTREG", "PLACREG", "REGISREG",
        "OWNERA", "OWNERB", "OWNERC", "OWNERD", "CAPTAINA", "CAPTAINB", "CAPTAINC",
        "PORTDEP", "PTDEPIMP", "DEPTREGIMP", "DEPTREGIMP1",
        "EMBPORT", "EMBREG", "PLAC1TRA", "PLAC2TRA", "PLAC3TRA", "REGEM1", "MJBYPTIMP", "MAJBYIMP", "MAJBYIMP1",
        "ARRPORT", "REGARR", "SLA1PORT", "ADPSALE1", "REGDIS1", "MJSLPTIMP", "MJSELIMP", "MJSELIMP1",
        "PORTRET", "RETRNREG", "FATE", "FATE2", "FATE3", "FATE4", "RESISTANCE",
        "SOURCEA", "SOURCEB", "SOURCEC",
    }

    seen_vids = set()
    print(f"Streaming TASTDB voyages from {libelles_csv}...")
    with open(libelles_csv, "r", encoding="utf-8-sig", newline="") as f_in:
        reader = csv.DictReader(f_in)
        src_headers = reader.fieldnames or []

        voyage_col_specs = [("voyageId:ID(Voyage)", "VOYAGEID", "id")]
        for col in src_headers:
            if col == "VOYAGEID":
                continue
            if col in int_cols:
                voyage_col_specs.append((f"{col}:int", col, "int"))
            elif col in float_cols:
                voyage_col_specs.append((f"{col}:float", col, "float"))
            elif col in keep_str_cols:
                voyage_col_specs.append((f"{col}:string", col, "str"))
        voyage_col_specs.append(("embarkedImputedOnly:boolean", "__IMP_EMB__", "imp_emb"))
        voyage_col_specs.append(("disembarkedImputedOnly:boolean", "__IMP_DIS__", "imp_dis"))
        voyage_col_specs.append(("summaryText:string", "__SUMMARY__", "summary"))

        voyages_csv_path = os.path.join(work_dir, "nodes_voyages.csv")
        with open(voyages_csv_path, "w", encoding="utf-8", newline="") as f_voy:
            v_writer = csv.writer(f_voy)
            v_writer.writerow([spec[0] for spec in voyage_col_specs])

            for r in reader:
                vid = clean_int_str(r.get("VOYAGEID", ""))
                if not vid or vid in seen_vids:
                    continue
                seen_vids.add(vid)
                raw_codes = raw_codes_by_vid.get(vid, {})

                ship_name = clean_str(r.get("SHIPNAME", ""))
                flag_imp = clean_str(r.get("NATINIMP", ""))
                flag_raw = clean_str(r.get("NATIONAL", ""))
                flag = flag_imp or flag_raw
                rig = clean_str(r.get("RIG", ""))
                tonnage = clean_float_str(r.get("TONNAGE", ""))
                tonmod = clean_float_str(r.get("TONMOD", ""))
                guns = clean_int_str(r.get("GUNS", ""))
                yrcons = clean_int_str(r.get("YRCONS", ""))
                yrreg = clean_int_str(r.get("YRREG", ""))
                year_am = clean_int_str(r.get("YEARAM", ""))
                year_dep = clean_int_str(r.get("YEARDEP", ""))
                emb_main = clean_str(r.get("MJBYPTIMP", "")) or clean_str(r.get("PLAC1TRA", ""))
                dis_main = clean_str(r.get("MJSLPTIMP", "")) or clean_str(r.get("SLA1PORT", ""))
                capt_a = clean_str(r.get("CAPTAINA", ""))
                fate = clean_str(r.get("FATE", ""))
                resistance = clean_str(r.get("RESISTANCE", ""))

                tslavesd = clean_int_str(r.get("TSLAVESD", ""))
                slaximp = clean_int_str(r.get("SLAXIMP", ""))
                slaarriv = clean_int_str(r.get("SLAARRIV", ""))
                slamimp = clean_int_str(r.get("SLAMIMP", ""))
                imp_emb = "true" if (not tslavesd and slaximp) else "false"
                imp_dis = "true" if (not slaarriv and slamimp) else "false"

                summary_parts = [
                    f"Voyage {vid}",
                    ship_name or "Unnamed Vessel",
                    f"({year_dep or year_am})",
                    flag,
                    f"Capt: {capt_a}" if capt_a else "",
                    f"{emb_main} -> {dis_main}" if (emb_main or dis_main) else "",
                    fate,
                    resistance,
                ]
                summary_text = " | ".join(p for p in summary_parts if p)

                out_row = []
                for _, src_col, kind in voyage_col_specs:
                    if kind == "id":
                        out_row.append(vid)
                    elif kind == "imp_emb":
                        out_row.append(imp_emb)
                    elif kind == "imp_dis":
                        out_row.append(imp_dis)
                    elif kind == "summary":
                        out_row.append(summary_text)
                    elif kind == "int":
                        out_row.append(clean_int_str(r.get(src_col, "")))
                    elif kind == "float":
                        out_row.append(clean_float_str(r.get(src_col, "")))
                    else:
                        out_row.append(clean_str(r.get(src_col, "")))
                v_writer.writerow(out_row)

                v_label = ship_name if ship_name else f"Unnamed Vessel #{vid}"
                v_key = f"{v_label}|{flag}|{rig}"
                v_id = slug_id("ves", v_key)
                if v_id not in vessels:
                    vessels[v_id] = {
                        "id": v_id, "name": v_label, "rig": rig, "flag": flag,
                        "tonnage": tonnage, "tonMod": tonmod, "guns": guns,
                        "yrcons": yrcons, "yrreg": yrreg, "count": 0,
                    }
                vessels[v_id]["count"] += 1
                rel_vessel_voyage.append((v_id, vid))

                plac_cons = clean_str(r.get("PLACCONS", ""))
                if plac_cons:
                    pc_id = add_place(plac_cons, "construction")
                    rel_vessel_constructed.add((v_id, pc_id, yrcons))
                    const_reg = clean_str(r.get("CONSTREG", ""))
                    if const_reg:
                        rel_place_region.add((pc_id, add_region(const_reg)))

                plac_reg = clean_str(r.get("PLACREG", ""))
                if plac_reg:
                    pr_id = add_place(plac_reg, "registration")
                    rel_vessel_registered.add((v_id, pr_id, yrreg))
                    regis_reg = clean_str(r.get("REGISREG", ""))
                    if regis_reg:
                        rel_place_region.add((pr_id, add_region(regis_reg)))

                for order, c_col in enumerate(["CAPTAINA", "CAPTAINB", "CAPTAINC"], start=1):
                    c_name = clean_str(r.get(c_col, ""))
                    if c_name:
                        cid = slug_id("cap", c_name)
                        if cid not in captains:
                            captains[cid] = {"id": cid, "name": c_name, "count": 0}
                        captains[cid]["count"] += 1
                        rel_captain_voyage.append((cid, vid, str(order)))

                for order, o_col in enumerate([f"OWNER{ch}" for ch in "ABCDEFGHIJKLMNOP"], start=1):
                    o_name = clean_str(r.get(o_col, ""))
                    if o_name:
                        oid = slug_id("own", o_name)
                        if oid not in owners:
                            owners[oid] = {"id": oid, "name": o_name, "count": 0}
                        owners[oid]["count"] += 1
                        rel_owner_voyage.append((oid, vid, str(order)))

                if flag_imp:
                    nid = add_nation(flag_imp, raw_codes.get("NATINIMP", ""))
                    rel_voyage_nation.append((vid, nid, "true"))
                elif flag_raw:
                    nid = add_nation(flag_raw, raw_codes.get("NATIONAL", ""))
                    rel_voyage_nation.append((vid, nid, "false"))

                port_dep = clean_str(r.get("PORTDEP", ""))
                pt_dep_imp = clean_str(r.get("PTDEPIMP", ""))
                dept_reg = clean_str(r.get("DEPTREGIMP", ""))
                dept_breg = clean_str(r.get("DEPTREGIMP1", ""))
                dept_reg_id = add_region(dept_reg, raw_codes.get("DEPTREGIMP", "")) if dept_reg else ""
                dept_breg_id = add_broad_region(dept_breg, raw_codes.get("DEPTREGIMP1", "")) if dept_breg else ""
                if dept_reg_id and dept_breg_id:
                    rel_region_broad.add((dept_reg_id, dept_breg_id))

                if port_dep:
                    dp_id = add_place(port_dep, "departure", raw_codes.get("PORTDEP", ""))
                    rel_voyage_departed.append((vid, dp_id, "false"))
                    if dept_reg_id:
                        rel_place_region.add((dp_id, dept_reg_id))
                elif pt_dep_imp:
                    dp_id = add_place(pt_dep_imp, "departure", raw_codes.get("PTDEPIMP", ""))
                    rel_voyage_departed.append((vid, dp_id, "true"))
                    if dept_reg_id:
                        rel_place_region.add((dp_id, dept_reg_id))

                for order, (p_col, r_col) in enumerate([("EMBPORT", "EMBREG"), ("EMBPORT2", "EMBREG2")], start=1):
                    ep = clean_str(r.get(p_col, ""))
                    if ep:
                        ep_id = add_place(ep, "intended_embarkation")
                        rel_voyage_intended_emb.append((vid, ep_id, str(order)))
                        er = clean_str(r.get(r_col, ""))
                        if er:
                            rel_place_region.add((ep_id, add_region(er)))

                emb_breg = clean_str(r.get("MAJBYIMP1", ""))
                emb_breg_id = add_broad_region(emb_breg, raw_codes.get("MAJBYIMP1", "")) if emb_breg else ""
                emb_reg_main = clean_str(r.get("MAJBYIMP", ""))
                emb_reg_main_id = add_region(emb_reg_main, raw_codes.get("MAJBYIMP", "")) if emb_reg_main else ""
                if emb_reg_main_id and emb_breg_id:
                    rel_region_broad.add((emb_reg_main_id, emb_breg_id))

                emb_linked_ids = set()
                for order, (p_col, r_col, c_col) in enumerate(
                    [("PLAC1TRA", "REGEM1", "NCAR13"), ("PLAC2TRA", "REGEM2", "NCAR15"), ("PLAC3TRA", "REGEM3", "NCAR17")],
                    start=1,
                ):
                    p_name = clean_str(r.get(p_col, ""))
                    if p_name:
                        pid = add_place(p_name, "embarkation")
                        emb_linked_ids.add(pid)
                        rel_voyage_embarked.append((vid, pid, str(order), "false", clean_int_str(r.get(c_col, ""))))
                        reg_n = clean_str(r.get(r_col, ""))
                        if reg_n:
                            rid = add_region(reg_n)
                            rel_place_region.add((pid, rid))
                            if emb_breg_id:
                                rel_region_broad.add((rid, emb_breg_id))

                mjby = clean_str(r.get("MJBYPTIMP", ""))
                if mjby:
                    pid = add_place(mjby, "embarkation", raw_codes.get("MJBYPTIMP", ""))
                    if pid not in emb_linked_ids:
                        rel_voyage_embarked.append((vid, pid, "0", "true", slaximp))
                    if emb_reg_main_id:
                        rel_place_region.add((pid, emb_reg_main_id))

                for order, (p_col, r_col) in enumerate([("ARRPORT", "REGARR"), ("ARRPORT2", "REGARR2")], start=1):
                    ap = clean_str(r.get(p_col, ""))
                    if ap:
                        ap_id = add_place(ap, "intended_disembarkation")
                        rel_voyage_intended_dis.append((vid, ap_id, str(order)))
                        ar = clean_str(r.get(r_col, ""))
                        if ar:
                            rel_place_region.add((ap_id, add_region(ar)))

                dis_breg = clean_str(r.get("MJSELIMP1", ""))
                dis_breg_id = add_broad_region(dis_breg, raw_codes.get("MJSELIMP1", "")) if dis_breg else ""
                dis_reg_main = clean_str(r.get("MJSELIMP", ""))
                dis_reg_main_id = add_region(dis_reg_main, raw_codes.get("MJSELIMP", "")) if dis_reg_main else ""
                if dis_reg_main_id and dis_breg_id:
                    rel_region_broad.add((dis_reg_main_id, dis_breg_id))

                dis_linked_ids = set()
                for order, (p_col, r_col, c_col) in enumerate(
                    [("SLA1PORT", "REGDIS1", "SLAS32"), ("ADPSALE1", "REGDIS2", "SLAS36"), ("ADPSALE2", "REGDIS3", "SLAS39")],
                    start=1,
                ):
                    p_name = clean_str(r.get(p_col, ""))
                    if p_name:
                        pid = add_place(p_name, "disembarkation")
                        dis_linked_ids.add(pid)
                        rel_voyage_disembarked.append((vid, pid, str(order), "false", clean_int_str(r.get(c_col, ""))))
                        reg_n = clean_str(r.get(r_col, ""))
                        if reg_n:
                            rid = add_region(reg_n)
                            rel_place_region.add((pid, rid))
                            if dis_breg_id:
                                rel_region_broad.add((rid, dis_breg_id))

                mjsl = clean_str(r.get("MJSLPTIMP", ""))
                if mjsl:
                    pid = add_place(mjsl, "disembarkation", raw_codes.get("MJSLPTIMP", ""))
                    if pid not in dis_linked_ids:
                        rel_voyage_disembarked.append((vid, pid, "0", "true", slamimp))
                    if dis_reg_main_id:
                        rel_place_region.add((pid, dis_reg_main_id))

                port_ret = clean_str(r.get("PORTRET", ""))
                if port_ret:
                    pr_id = add_place(port_ret, "return")
                    rel_voyage_returned.append((vid, pr_id))
                    ret_reg = clean_str(r.get("RETRNREG", ""))
                    ret_breg = clean_str(r.get("RETRNREG1", ""))
                    if ret_reg:
                        rr_id = add_region(ret_reg, raw_codes.get("RETRNREG", ""))
                        rel_place_region.add((pr_id, rr_id))
                        if ret_breg:
                            rel_region_broad.add((rr_id, add_broad_region(ret_breg, raw_codes.get("RETRNREG1", ""))))

                for order, s_col in enumerate([f"SOURCE{ch}" for ch in "ABCDEFGHIJKLMNOPQR"], start=1):
                    src_txt = clean_str(r.get(s_col, ""))
                    if src_txt:
                        sid = add_source(src_txt, "SlaveVoyages_TASTDB", "colonial_register")
                        rel_voyage_source.append((vid, sid, str(order)))

                for level, f_col in [("particular", "FATE"), ("slaves", "FATE2"), ("capture", "FATE3"), ("owner", "FATE4")]:
                    f_val = clean_str(r.get(f_col, ""))
                    if f_val:
                        out_id = slug_id("out", f"{level}|{f_val}")
                        if out_id not in outcomes:
                            outcomes[out_id] = {"id": out_id, "label": f_val, "category": level, "count": 0}
                        outcomes[out_id]["count"] += 1
                        rel_voyage_outcome.append((vid, out_id, level))

                if resistance:
                    res_id = slug_id("res", resistance)
                    if res_id not in resistances:
                        resistances[res_id] = {"id": res_id, "label": resistance, "count": 0}
                    resistances[res_id]["count"] += 1
                    rel_voyage_resistance.append((vid, res_id))

    # 3. Load African Names Database (67,460 named individuals)
    an_linked = 0
    if os.path.exists(african_names_csv):
        print(f"Streaming African Names Database from {african_names_csv}...")
        with open(african_names_csv, "r", encoding="utf-8-sig", newline="") as f:
            for r in csv.DictReader(f):
                an_id = clean_int_str(r.get("id", ""))
                name = clean_str(r.get("name", ""))
                if not name:
                    continue
                pid = f"p_an_{an_id}" if an_id else slug_id("p_an", name + clean_str(r.get("voyageId", "")))
                if pid in persons:
                    continue
                age = clean_int_str(r.get("age", ""))
                height = clean_float_str(r.get("height", ""))
                sexage = clean_str(r.get("sexage", ""))
                gender = normalize_gender(sexage)
                country = clean_str(r.get("country", ""))
                vid = clean_int_str(r.get("voyageId", ""))
                ship = clean_str(r.get("shipname", ""))
                datearr = clean_int_str(r.get("datearr", ""))
                buypt = clean_str(r.get("majbuypt", ""))
                selpt = clean_str(r.get("majselpt", ""))
                src_ref = clean_str(r.get("source", ""))

                birth_yr = ""
                if datearr and age:
                    try:
                        by = int(datearr) - int(age)
                        if 1400 < by < 1900:
                            birth_yr = str(by)
                    except Exception:
                        pass

                persons[pid] = {
                    "id": pid,
                    "name": name,
                    "africanName": name,
                    "aliases": country,
                    "role": "liberated_african",
                    "gender": gender,
                    "age": age,
                    "heightInches": height,
                    "ethnonym": country or "Liberated African register",
                    "birthYearEst": birth_yr,
                    "arrivalYear": datearr,
                    "shipName": ship,
                    "voyageId": vid if vid in seen_vids else "",
                    "isCurated": "false",
                    "summaryText": " | ".join(x for x in [name, country, gender, f"Ship: {ship}" if ship else "", f"Voyage {vid}" if vid else "", buypt, selpt, datearr] if x),
                }

                if vid and vid in seen_vids:
                    rel_person_voyage.append((pid, vid, datearr, ship))
                    an_linked += 1
                if buypt:
                    pl_id = add_place(buypt, "embarkation")
                    if pl_id:
                        rel_person_embarked.append((pid, pl_id))
                if selpt:
                    pl_id = add_place(selpt, "disembarkation")
                    if pl_id:
                        rel_person_disembarked.append((pid, pl_id))
                if src_ref:
                    sid = add_source(
                        src_ref,
                        "AfricanNamesDatabase",
                        "abolitionist_court_register",
                        f"Liberated Africans Register {src_ref}",
                        f"Mixed Commission / Vice-Admiralty court register ({src_ref}) recording African names, ages, heights, and origins of liberated captives.",
                        datearr,
                        "false",
                    )
                    rel_person_source.append((pid, sid))
    print(f"African Names loaded: {len(persons)} persons ({an_linked} linked directly to TASTDB voyages)")

    # 4. Load SPSS Codebook 2019 methodological sections
    if os.path.exists(codebook_json):
        with open(codebook_json, "r", encoding="utf-8") as f:
            sections = json.load(f)
        for sec in sections:
            title = clean_str(sec.get("title", ""))
            content = clean_str(sec.get("content", ""))
            cat = clean_str(sec.get("category", ""))
            sec_id = clean_str(sec.get("id", ""))
            if title and content:
                add_source(
                    f"SPSS_Codebook_2019:{sec_id}",
                    "SlaveVoyages_SPSS_Codebook_2019",
                    "methodology_codebook",
                    title,
                    content[:2000],
                    "2019",
                    "false",
                )

    # 5. Add documented first-person narratives & landmark court/abolitionist sources
    # Every curated historical biography/narrative is explicitly marked isCurated="true"
    # and linked to real TASTDB voyages where they exist (e.g. Zong=84106, Brookes=80666, Clotilda=36990, Concorde=30090).
    curated_sources = [
        (
            "BL-1789-Equiano",
            "EquianoNarrative",
            "first_person_narrative",
            "The Interesting Narrative of the Life of Olaudah Equiano, or Gustavus Vassa, the African (1789)",
            "First-person autobiography of Olaudah Equiano (c. 1745–1797), kidnapped in Essaka (Igboland), Middle Passage survivor, enslaved aboard Royal Navy and merchant vessels, who purchased his manumission from Quaker merchant Robert King in 1766 for £40 and became a leading abolitionist voice in London alongside the Sons of Africa.",
            "1789",
            [("p_equiano", "Olaudah Equiano", "Gustavus Vassa;The African", "abolitionist_author", "male", "Igbo", "1745")],
            [],
        ),
        (
            "USSC-1841-40US518-Amistad",
            "US_Supreme_Court",
            "abolitionist_court_register",
            "United States v. The Amistad, 40 U.S. 518 (1841)",
            "In July 1839, fifty-three Mende captives illegally transported from Sierra Leone (Lomboko) to Havana revolted aboard the coastal schooner La Amistad under Sengbe Pieh (Joseph Cinqué). Argued before the U.S. Supreme Court by John Quincy Adams, the Court ruled they were kidnapped freeborn Africans and ordered their release.",
            "1841",
            [("p_cinque", "Sengbe Pieh", "Joseph Cinqué;Cinque", "rebel_leader", "male", "Mende", "1814")],
            [],
        ),
        (
            "KB-1783-Gregson-v-Gilbert-Zong",
            "NationalArchives_UK",
            "abolitionist_court_register",
            "Gregson v. Gilbert (1783) — The Zong Massacre Insurance Trial (Voyage 84106)",
            "Liverpool syndicate Gregson sued insurers for cargo loss after Captain Luke Collingwood ordered more than 130 enslaved Africans thrown overboard alive from the ship Zong in November 1781 en route to Black River, Jamaica (TASTDB Voyage 84106: 440 embarked on the Gold Coast, 208 disembarked). Outrage spurred Olaudah Equiano and Granville Sharp.",
            "1783",
            [],
            ["84106"],
        ),
        (
            "SEAST-1788-Brookes-Diagram",
            "SEAST_Abolition",
            "abolitionist_record",
            "Stowage of the British Slave Ship Brookes under the Regulated Slave Trade Act of 1788 (Voyage 80666)",
            "Abolitionist diagram published by Thomas Clarkson and the Society for Effecting the Abolition of the Slave Trade showing 454 people packed into the Liverpool ship Brooks/Brookes, while parliamentary testimony proved Captain Clement Noble and earlier voyages (TASTDB Voyage 80666 in 1787 under Thomas Molyneux: 609 embarked on the Gold Coast, 590 disembarked at Kingston) carried over 600 captives.",
            "1788",
            [],
            ["80666"],
        ),
        (
            "AL-1860-Clotilda-Barracoon",
            "Barracoon_OralHistory",
            "first_person_narrative",
            "Clotilda (1860, Voyage 36990) & Kossola / Cudjo Lewis — Barracoon Testimony",
            "In 1860 Captain William Foster sailed the schooner Clotilda illegally to Whydah (Ouidah) and landed 110 captives at Mobile, Alabama (TASTDB Voyage 36990), scuttling and burning the ship to hide the crime. Survivor Oluale Kossola (Cudjo Lewis, c. 1841–1935) founded Africatown and recounted his capture, barracoons at Ouidah, and Middle Passage to Zora Neale Hurston.",
            "1927",
            [("p_kossola", "Oluale Kossola", "Cudjo Lewis;Cudjoe Kazoola Lewis", "survivor_narrator", "male", "Yoruba (Takpa)", "1841")],
            ["36990"],
        ),
        (
            "BL-1831-Mary-Prince",
            "MaryPrinceNarrative",
            "first_person_narrative",
            "The History of Mary Prince, a West Indian Slave, Related by Herself (1831)",
            "First account of the life of a Black woman published in Britain. Born enslaved in Bermuda (c. 1788), forced to work the lethal salt ponds of Turks Island and in Antigua before reaching London in 1828 and petitioning Parliament for abolition.",
            "1831",
            [("p_mary_prince", "Mary Prince", "Mary James;Molly", "abolitionist_author", "female", "Bermudian", "1788")],
            [],
        ),
        (
            "DET-1854-Baquaqua",
            "BaquaquaBiography",
            "first_person_narrative",
            "Biography of Mahommah G. Baquaqua, a Native of Zoogoo, in the Interior of Africa (1854)",
            "Autobiography of Mahommah Gardo Baquaqua (born c. 1824 in Djougou, modern Benin), enslaved and shipped illegally through Whydah (Ouidah) to Pernambuco, Brazil in the 1840s during the clandestine slave trade, who escaped in New York harbor in 1847 with abolitionist help.",
            "1854",
            [("p_baquaqua", "Mahommah Gardo Baquaqua", "Gardo Baquaqua", "abolitionist_author", "male", "Dendi-Hausa", "1824")],
            [],
        ),
        (
            "ANOM-1825-Clandestine-Trade-Note",
            "Historiographical_Methodology",
            "methodology_codebook",
            "Colonial Customs Fraud & Post-1815 Clandestine Slave Trade Under-Reporting (Cuba & Brazil)",
            "After bilateral abolition treaties (1815–1831), illegal transatlantic voyages to Cuba and Brazil routinely falsified ship manifests, sailed under multiple flags, landed captives on unpatrolled beaches, or had zero customs declaration. Official colonial port registers systematically under-count illegal landings; TASTDB combines British Foreign Office FO 84 naval patrols, Mixed Commission registers, and demographic imputation (SLAXIMP/SLAMIMP vs raw TSLAVESD/SLAARRIV).",
            "1825",
            [],
            [],
        ),
    ]

    for cit, sdb, persp, title, content, yr, p_list, v_links in curated_sources:
        sid = add_source(cit, sdb, persp, title, content, yr, "true")
        for (pid, pname, aliases, role, gender, eth, byr) in p_list:
            persons[pid] = {
                "id": pid,
                "name": pname,
                "africanName": pname.split()[0],
                "aliases": aliases,
                "role": role,
                "gender": gender,
                "age": "",
                "heightInches": "",
                "ethnonym": eth,
                "birthYearEst": byr,
                "arrivalYear": yr,
                "shipName": "",
                "voyageId": v_links[0] if v_links and v_links[0] in seen_vids else "",
                "isCurated": "true",
                "summaryText": f"{pname} ({aliases}) | {role} | {eth} | {title}",
            }
            rel_person_source.append((pid, sid))
            for vid in v_links:
                if vid in seen_vids:
                    rel_person_voyage.append((pid, vid, yr, ""))
        for vid in v_links:
            if vid in seen_vids:
                rel_voyage_source.append((vid, sid, "99"))

    def write_csv(filename, header, rows):
        path = os.path.join(work_dir, filename)
        with open(path, "w", encoding="utf-8", newline="") as f:
            w = csv.writer(f)
            w.writerow(header)
            w.writerows(rows)

    write_csv(
        "nodes_vessels.csv",
        ["vesselId:ID(Vessel)", "name:string", "rig:string", "flag:string", "tonnage:float", "tonMod:float", "guns:int", "yearConstructed:int", "yearRegistered:int", "voyageCount:int"],
        [[v["id"], v["name"], v["rig"], v["flag"], v["tonnage"], v["tonMod"], v["guns"], v["yrcons"], v["yrreg"], v["count"]] for v in vessels.values()],
    )
    write_csv(
        "nodes_captains.csv",
        ["captainId:ID(Captain)", "name:string", "voyageCount:int"],
        [[c["id"], c["name"], c["count"]] for c in captains.values()],
    )
    write_csv(
        "nodes_owners.csv",
        ["ownerId:ID(Owner)", "name:string", "voyageCount:int"],
        [[o["id"], o["name"], o["count"]] for o in owners.values()],
    )
    write_csv(
        "nodes_places.csv",
        ["placeId:ID(Place)", "name:string", "spssCode:string", "roles:string[]", "latitude:float", "longitude:float", "aliases:string"],
        [[p["id"], p["name"], p["spssCode"], ";".join(sorted(p["roles"])), p["lat"], p["lon"], p["aliases"]] for p in places.values()],
    )
    write_csv(
        "nodes_regions.csv",
        ["regionId:ID(Region)", "name:string", "spssCode:string"],
        [[r["id"], r["name"], r["spssCode"]] for r in regions.values()],
    )
    write_csv(
        "nodes_broad_regions.csv",
        ["broadRegionId:ID(BroadRegion)", "name:string", "spssCode:string"],
        [[b["id"], b["name"], b["spssCode"]] for b in broad_regions.values()],
    )
    write_csv(
        "nodes_nations.csv",
        ["nationId:ID(Nation)", "name:string", "spssCode:string", "voyageCount:int"],
        [[n["id"], n["name"], n["spssCode"], n["count"]] for n in nations.values()],
    )
    write_csv(
        "nodes_sources.csv",
        ["sourceId:ID(ArchiveSource)", "citation:string", "sourceDb:string", "perspective:string", "title:string", "content:string", "year:int", "isCurated:boolean", "voyageCount:int"],
        [[s["id"], s["citation"], s["sourceDb"], s["perspective"], s["title"], s["content"], s["year"], s["isCurated"], s["count"]] for s in sources.values()],
    )
    write_csv(
        "nodes_outcomes.csv",
        ["outcomeId:ID(Outcome)", "label:string", "category:string", "voyageCount:int"],
        [[o["id"], o["label"], o["category"], o["count"]] for o in outcomes.values()],
    )
    write_csv(
        "nodes_resistances.csv",
        ["resistanceId:ID(Resistance)", "label:string", "voyageCount:int"],
        [[r["id"], r["label"], r["count"]] for r in resistances.values()],
    )
    write_csv(
        "nodes_variables.csv",
        ["varId:ID(Variable)", "code:string", "label:string"],
        [[f"var_{code}", code, lbl] for code, lbl in variables_rows],
    )
    write_csv(
        "nodes_persons.csv",
        ["personId:ID(Person)", "name:string", "africanName:string", "aliases:string", "role:string", "gender:string", "age:int", "heightInches:float", "ethnonym:string", "birthYearEst:int", "arrivalYear:int", "shipName:string", "voyageId:int", "isCurated:boolean", "summaryText:string"],
        [[p["id"], p["name"], p["africanName"], p["aliases"], p["role"], p["gender"], p["age"], p["heightInches"], p["ethnonym"], p["birthYearEst"], p["arrivalYear"], p["shipName"], p["voyageId"], p["isCurated"], p["summaryText"]] for p in persons.values()],
    )

    write_csv("rel_operated_voyage.csv", [":START_ID(Vessel)", ":END_ID(Voyage)"], rel_vessel_voyage)
    write_csv("rel_commanded.csv", [":START_ID(Captain)", ":END_ID(Voyage)", "order:int"], rel_captain_voyage)
    write_csv("rel_owned_voyage.csv", [":START_ID(Owner)", ":END_ID(Voyage)", "order:int"], rel_owner_voyage)
    write_csv("rel_under_flag.csv", [":START_ID(Voyage)", ":END_ID(Nation)", "imputed:boolean"], rel_voyage_nation)
    write_csv("rel_departed_from.csv", [":START_ID(Voyage)", ":END_ID(Place)", "imputed:boolean"], rel_voyage_departed)
    write_csv("rel_intended_embarkation.csv", [":START_ID(Voyage)", ":END_ID(Place)", "order:int"], rel_voyage_intended_emb)
    write_csv("rel_embarked_at.csv", [":START_ID(Voyage)", ":END_ID(Place)", "order:int", "principal:boolean", "captives:int"], rel_voyage_embarked)
    write_csv("rel_intended_disembarkation.csv", [":START_ID(Voyage)", ":END_ID(Place)", "order:int"], rel_voyage_intended_dis)
    write_csv("rel_disembarked_at.csv", [":START_ID(Voyage)", ":END_ID(Place)", "order:int", "principal:boolean", "captives:int"], rel_voyage_disembarked)
    write_csv("rel_returned_to.csv", [":START_ID(Voyage)", ":END_ID(Place)"], rel_voyage_returned)
    write_csv("rel_constructed_at.csv", [":START_ID(Vessel)", ":END_ID(Place)", "year:int"], sorted(rel_vessel_constructed))
    write_csv("rel_registered_at.csv", [":START_ID(Vessel)", ":END_ID(Place)", "year:int"], sorted(rel_vessel_registered))
    write_csv("rel_in_region.csv", [":START_ID(Place)", ":END_ID(Region)"], sorted(rel_place_region))
    write_csv("rel_in_broad_region.csv", [":START_ID(Region)", ":END_ID(BroadRegion)"], sorted(rel_region_broad))
    write_csv("rel_documented_in.csv", [":START_ID(Voyage)", ":END_ID(ArchiveSource)", "order:int"], rel_voyage_source)
    write_csv("rel_had_outcome.csv", [":START_ID(Voyage)", ":END_ID(Outcome)", "level:string"], rel_voyage_outcome)
    write_csv("rel_experienced_resistance.csv", [":START_ID(Voyage)", ":END_ID(Resistance)"], rel_voyage_resistance)
    write_csv("rel_traveled_on.csv", [":START_ID(Person)", ":END_ID(Voyage)", "year:int", "ship:string"], rel_person_voyage)
    write_csv("rel_person_embarked.csv", [":START_ID(Person)", ":END_ID(Place)"], rel_person_embarked)
    write_csv("rel_person_disembarked.csv", [":START_ID(Person)", ":END_ID(Place)"], rel_person_disembarked)
    write_csv("rel_person_documented_in.csv", [":START_ID(Person)", ":END_ID(ArchiveSource)"], rel_person_source)

    print("CSVs ready. Running `relate import`...")
    relate_bin = shutil.which("relate") or os.path.expanduser("~/.local/bin/relate")
    if os.path.exists(out_rl):
        os.remove(out_rl)

    env = os.environ.copy()
    env["DO_NOT_TRACK"] = "1"

    cmd = [
        relate_bin, "import", "--database", out_rl,
        "--nodes", f"Voyage={work_dir}/nodes_voyages.csv",
        "--nodes", f"Vessel={work_dir}/nodes_vessels.csv",
        "--nodes", f"Captain={work_dir}/nodes_captains.csv",
        "--nodes", f"Owner={work_dir}/nodes_owners.csv",
        "--nodes", f"Place={work_dir}/nodes_places.csv",
        "--nodes", f"Region={work_dir}/nodes_regions.csv",
        "--nodes", f"BroadRegion={work_dir}/nodes_broad_regions.csv",
        "--nodes", f"Nation={work_dir}/nodes_nations.csv",
        "--nodes", f"ArchiveSource={work_dir}/nodes_sources.csv",
        "--nodes", f"Outcome={work_dir}/nodes_outcomes.csv",
        "--nodes", f"Resistance={work_dir}/nodes_resistances.csv",
        "--nodes", f"Variable={work_dir}/nodes_variables.csv",
        "--nodes", f"Person={work_dir}/nodes_persons.csv",
        "--relationships", f"OPERATED_VOYAGE={work_dir}/rel_operated_voyage.csv",
        "--relationships", f"COMMANDED={work_dir}/rel_commanded.csv",
        "--relationships", f"OWNED_VOYAGE={work_dir}/rel_owned_voyage.csv",
        "--relationships", f"UNDER_FLAG={work_dir}/rel_under_flag.csv",
        "--relationships", f"DEPARTED_FROM={work_dir}/rel_departed_from.csv",
        "--relationships", f"INTENDED_EMBARKATION={work_dir}/rel_intended_embarkation.csv",
        "--relationships", f"EMBARKED_AT={work_dir}/rel_embarked_at.csv",
        "--relationships", f"INTENDED_DISEMBARKATION={work_dir}/rel_intended_disembarkation.csv",
        "--relationships", f"DISEMBARKED_AT={work_dir}/rel_disembarked_at.csv",
        "--relationships", f"RETURNED_TO={work_dir}/rel_returned_to.csv",
        "--relationships", f"CONSTRUCTED_AT={work_dir}/rel_constructed_at.csv",
        "--relationships", f"REGISTERED_AT={work_dir}/rel_registered_at.csv",
        "--relationships", f"IN_REGION={work_dir}/rel_in_region.csv",
        "--relationships", f"IN_BROAD_REGION={work_dir}/rel_in_broad_region.csv",
        "--relationships", f"DOCUMENTED_IN={work_dir}/rel_documented_in.csv",
        "--relationships", f"HAD_OUTCOME={work_dir}/rel_had_outcome.csv",
        "--relationships", f"EXPERIENCED_RESISTANCE={work_dir}/rel_experienced_resistance.csv",
        "--relationships", f"TRAVELED_ON={work_dir}/rel_traveled_on.csv",
        "--relationships", f"PERSON_EMBARKED_AT={work_dir}/rel_person_embarked.csv",
        "--relationships", f"PERSON_DISEMBARKED_AT={work_dir}/rel_person_disembarked.csv",
        "--relationships", f"PERSON_DOCUMENTED_IN={work_dir}/rel_person_documented_in.csv",
    ]
    subprocess.run(cmd, check=True, env=env)

    print("Building FULLTEXT, RANGE, and WGS-84 POINT indexes inside Relate...")
    ddl_statements = """
    MATCH (p:Place) WHERE p.latitude IS NOT NULL AND p.longitude IS NOT NULL
    SET p.location = point({latitude: p.latitude, longitude: p.longitude});
    CREATE POINT INDEX place_loc_idx IF NOT EXISTS FOR (p:Place) ON (p.location);
    CREATE FULLTEXT INDEX voyage_fts IF NOT EXISTS FOR (v:Voyage) ON EACH [v.summaryText, v.SHIPNAME, v.CAPTAINA, v.MJBYPTIMP, v.MJSLPTIMP, v.FATE, v.RESISTANCE];
    CREATE FULLTEXT INDEX vessel_fts IF NOT EXISTS FOR (ve:Vessel) ON EACH [ve.name, ve.flag, ve.rig];
    CREATE FULLTEXT INDEX captain_fts IF NOT EXISTS FOR (c:Captain) ON EACH [c.name];
    CREATE FULLTEXT INDEX owner_fts IF NOT EXISTS FOR (o:Owner) ON EACH [o.name];
    CREATE FULLTEXT INDEX place_fts IF NOT EXISTS FOR (p:Place) ON EACH [p.name, p.aliases];
    CREATE FULLTEXT INDEX source_fts IF NOT EXISTS FOR (s:ArchiveSource) ON EACH [s.citation, s.title, s.content];
    CREATE FULLTEXT INDEX person_fts IF NOT EXISTS FOR (pe:Person) ON EACH [pe.name, pe.aliases, pe.ethnonym, pe.summaryText];
    CREATE FULLTEXT INDEX variable_fts IF NOT EXISTS FOR (va:Variable) ON EACH [va.code, va.label];
    CREATE INDEX voyage_yearam_idx IF NOT EXISTS FOR (v:Voyage) ON (v.YEARAM);
    CREATE INDEX voyage_yeardep_idx IF NOT EXISTS FOR (v:Voyage) ON (v.YEARDEP);
    CREATE INDEX person_role_idx IF NOT EXISTS FOR (pe:Person) ON (pe.role);
    """
    subprocess.run([relate_bin, "-d", out_rl, ddl_statements], check=True, env=env)

    # Compact into a clean zero-WAL single-file .rl bundle via `relate clone`
    compact_rl = out_rl + ".compact.rl"
    if os.path.exists(compact_rl):
        os.remove(compact_rl)
    subprocess.run([relate_bin, "clone", out_rl, compact_rl], check=True, env=env)
    os.replace(compact_rl, out_rl)

    shutil.rmtree(work_dir, ignore_errors=True)
    subprocess.run([relate_bin, "info", "-d", out_rl], check=True, env=env)


if __name__ == "__main__":
    main()
