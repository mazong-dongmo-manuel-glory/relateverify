#!/usr/bin/env python3
"""Create a provenance-preserving, searchable graph index from SlaveVoyages exports.

This does not alter the read-only Relate bundle. It writes JSONL snapshots that
can be reviewed and ingested by a later full database rebuild.
"""
import csv
import hashlib
import json
import os
import re
from collections import Counter

ROOT = "data/source_archive/slavevoyages"
OUT = os.path.join(ROOT, "structured")
EXPORTS = [
    ("trans-atlantic", os.path.join(ROOT, "trans-atlantic-current-export.csv")),
    ("intra-american", os.path.join(ROOT, "intra-american-current-export.csv")),
]


def clean(value):
    return re.sub(r"\s+", " ", (value or "").replace("\ufeff", "")).strip()


def usable(value):
    return clean(value).casefold() not in {"", "0", "0.0", "--", "—", "-", ":", "n/a", "na", "null", "none"}


def stable_id(*parts):
    raw = "\x1f".join(clean(p).casefold() for p in parts)
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()[:20]


def dump_line(handle, record):
    handle.write(json.dumps(record, ensure_ascii=False, separators=(",", ":")) + "\n")


def split_citations(raw):
    # Pipe is the source export's citation separator. Preserve each exact citation.
    return [clean(part) for part in (raw or "").split("|") if clean(part)]


def main():
    os.makedirs(OUT, exist_ok=True)
    manifest = {
        "created_from": "official SlaveVoyages table exports",
        "archive_access_date": "2026-12-05",
        "site_state_observations": {
            "african_origins_rows_displayed_online": 75237,
            "african_origins_full_current_export_saved": False,
            "note": "The current African Origins table did not expose a complete export during collection; the local 67,460-row file is an earlier official download.",
        },
        "files": [],
        "archived_supporting_files": [],
        "join_policy": "Only explicit dataset IDs or exact recorded references create edges. Shared names are searchable mentions, not proof of shared identity.",
    }
    stats = Counter()
    written_nodes = set()

    def emit_node(handle, record):
        # One searchable mention node per exact label and role, even when cited
        # by thousands of voyages. Edges retain each separate occurrence.
        if record["id"] not in written_nodes:
            dump_line(handle, record)
            written_nodes.add(record["id"])
    with open(os.path.join(OUT, "nodes.jsonl"), "w", encoding="utf-8") as nodes, \
         open(os.path.join(OUT, "relationships.jsonl"), "w", encoding="utf-8") as edges, \
         open(os.path.join(OUT, "voyages.jsonl"), "w", encoding="utf-8") as voyages:
        voyage_ids = {}
        pending = []
        for scope, path in EXPORTS:
            with open(path, encoding="utf-8-sig", newline="") as source:
                reader = csv.DictReader(source)
                fields = reader.fieldnames or []
                rows = list(reader)
            ids = set()
            for row in rows:
                rid = clean(row.get("Voyage ID"))
                if usable(rid):
                    ids.add(rid)
            voyage_ids[scope] = ids
            manifest["files"].append({"path": os.path.basename(path), "dataset": scope, "rows": len(rows), "columns": len(fields), "sha256": file_hash(path)})
            stats[f"{scope}_voyages"] = len(rows)
            for row in rows:
                rid = clean(row.get("Voyage ID"))
                if not usable(rid):
                    stats[f"{scope}_rows_without_id"] += 1
                    continue
                vid = f"voyage:{scope}:{rid}"
                imputed = [field for field in fields if "(imp)" in field.casefold()]
                normalized = {
                    "id": vid,
                    "dataset": scope,
                    "source_record_id": rid,
                    "vessel_name": clean(row.get("Name of vessel")),
                    "year_arrived": clean(row.get("Year arrived with captives")),
                    "embarked": clean(row.get("Total embarked (IMP)")),
                    "disembarked": clean(row.get("Total disembarked (IMP)")),
                    "departure": clean(row.get("Imputed Place where vessel's voyage began")),
                    "purchase_place": clean(row.get("Imputed principal place of captive purchase")),
                    "arrival_place": clean(row.get("Imputed principal port of captive disembarkation")),
                    "sources_raw": row.get("Sources", ""),
                    "enslavers_raw": row.get("Enslavers", ""),
                    "imputed_variable_labels": imputed,
                    "source_file": os.path.basename(path),
                }
                dump_line(voyages, normalized)
                emit_node(nodes, {"id": vid, "type": "voyage", "dataset": scope, "record_id": rid, "identity_basis": "official dataset record ID"})
                stats["voyage_nodes"] += 1
                for field, kind in [("Name of vessel", "vessel_name"),
                                    ("Imputed Place where vessel's voyage began", "place_mention"),
                                    ("Imputed principal place of captive purchase", "place_mention"),
                                    ("Imputed principal port of captive disembarkation", "place_mention"),
                                    ("Imputed region where voyage began", "region_mention"),
                                    ("Imputed principal region of captive disembarkation", "region_mention"),
                                    ("Imputed Principal region of captive purchase", "region_mention")]:
                    value = clean(row.get(field))
                    if not usable(value):
                        continue
                    mid = f"mention:{scope}:{kind}:{stable_id(kind, value)}"
                    emit_node(nodes, {"id": mid, "type": kind, "dataset": scope, "label": value, "identity_status": "unverified label; may refer to multiple historical entities", "source_field": field})
                    dump_line(edges, {"from": vid, "to": mid, "type": "has_recorded_label", "role": field, "imputed_variable": "(IMP)" in field, "recorded_year": clean(row.get("Year arrived with captives"))})
                    stats["mention_edges"] += 1
                for field, kind in [("Enslavers", "enslaver_attribution"), ("Sources", "source_citation")]:
                    raw = row.get(field, "") or ""
                    pieces = split_citations(raw) if field == "Sources" else ([clean(raw)] if usable(raw) else [])
                    for value in pieces:
                        mid = f"mention:{scope}:{kind}:{stable_id(kind, value)}"
                        emit_node(nodes, {"id": mid, "type": kind, "dataset": scope, "label": value, "identity_status": "literal exported attribution/citation", "source_field": field})
                        dump_line(edges, {"from": vid, "to": mid, "type": "attributed_to" if field == "Enslavers" else "cites", "role": field})
                        stats["source_and_attribution_edges"] += 1

        # African Origins records point to Atlantic voyages by their explicit voyageId.
        names_path = os.path.join(ROOT, "AfricanNamesDatabase.csv")
        if os.path.exists(names_path):
            with open(names_path, encoding="utf-8-sig", newline="") as source:
                reader = csv.DictReader(source)
                fields = reader.fieldnames or []
                # The source file's first header contains a quoted UTF-8 BOM in some releases.
                id_field = next((f for f in fields if clean(f).strip('"').casefold() in {"id", "ï»¿\"id\""}), fields[0] if fields else "")
                for row in reader:
                    raw_id = clean(row.get(id_field))
                    if not usable(raw_id):
                        continue
                    pid = f"person:african-origins:{raw_id}"
                    emit_node(nodes, {"id": pid, "type": "documented_person", "dataset": "african-origins-legacy", "record_id": raw_id, "label": clean(row.get("name")), "identity_basis": "African Origins record ID", "source_file": os.path.basename(names_path)})
                    recorded_year = clean(row.get("datearr"))
                    ship_name = clean(row.get("shipname"))
                    if usable(ship_name):
                        ship_id = f"mention:african-origins-legacy:vessel_name:{stable_id('vessel_name', ship_name)}"
                        emit_node(nodes, {"id": ship_id, "type": "vessel_name", "dataset": "african-origins-legacy", "label": ship_name, "identity_status": "name recorded for this person; vessel identity not independently confirmed", "source_field": "shipname"})
                        dump_line(edges, {"from": pid, "to": ship_id, "type": "recorded_on_named_vessel", "role": "shipname", "recorded_year": recorded_year, "join_basis": "ship name written in the person record; no identity merge by name"})
                    for field in ("majbuypt", "majselpt"):
                        place_name = clean(row.get(field))
                        if not usable(place_name):
                            continue
                        place_id = f"mention:african-origins-legacy:place_mention:{stable_id('place_mention', place_name)}"
                        emit_node(nodes, {"id": place_id, "type": "place_mention", "dataset": "african-origins-legacy", "label": place_name, "identity_status": "place label as transcribed in the person record", "source_field": field})
                        dump_line(edges, {"from": pid, "to": place_id, "type": "recorded_at_place", "role": field, "recorded_year": recorded_year, "join_basis": f"explicit {field} value in the person record"})
                    raw_voyage = clean(row.get("voyageId"))
                    if usable(raw_voyage):
                        target = f"voyage:trans-atlantic:{raw_voyage}"
                        resolved = raw_voyage in voyage_ids.get("trans-atlantic", set())
                        if not resolved:
                            emit_node(nodes, {"id": target, "type": "unresolved_voyage_reference", "dataset": "trans-atlantic", "record_id": raw_voyage, "identity_status": "reference not present in current export"})
                        dump_line(edges, {"from": pid, "to": target, "type": "recorded_in_voyage", "join_basis": "explicit African Origins voyageId", "resolved_in_current_export": resolved, "source_record_id": raw_id, "recorded_year": recorded_year, "recorded_ship_name": ship_name})
                        stats["african_origins_voyage_links"] += 1
                        if not resolved:
                            stats["unresolved_african_origins_voyage_links"] += 1
                    stats["african_origins_people"] += 1
    supporting = {
        "AfricanNamesDatabase.csv": "https://legacy-aws.slavevoyages.org/documents/download/AfricanNamesDatabase.csv",
        "tastdb-exp-2019.csv": "https://legacy-aws.slavevoyages.org/documents/download/tastdb-exp-2019.csv",
        "I-Am1.0.csv": "https://legacy-aws.slavevoyages.org/documents/download/I-Am1.0.csv",
        "versions/tastdb-2010.csv": "https://legacy-aws.slavevoyages.org/documents/download/tastdb-2010.csv",
        "versions/tastdb-2016.csv": "https://legacy-aws.slavevoyages.org/documents/download/tastdb-2016.csv",
        "documentation/SPSS_Codebook_2019.pdf": "https://legacy-aws.slavevoyages.org/documents/download/SPSS_Codebook_2019.pdf",
        "documentation/2010-estimates-excel.xlsx": "https://legacy-aws.slavevoyages.org/documents/download/2010-estimates-excel.xlsx",
        "documentation/2010-estimates-method.pdf": "https://legacy-aws.slavevoyages.org/documents/download/2010estimates-method.pdf",
    }
    for relative, url in supporting.items():
        path = os.path.join(ROOT, relative)
        if not os.path.isfile(path):
            continue
        item = {"path": relative, "source_url": url, "bytes": os.path.getsize(path), "sha256": file_hash(path)}
        if relative.lower().endswith(".csv"):
            with open(path, encoding="utf-8-sig", errors="replace", newline="") as source:
                reader = csv.reader(source)
                item["columns"] = len(next(reader, []))
                item["rows"] = sum(1 for _ in reader)
        manifest["archived_supporting_files"].append(item)
    manifest["counts"] = dict(stats)
    with open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8") as output:
        json.dump(manifest, output, ensure_ascii=False, indent=2)


def file_hash(path):
    digest = hashlib.sha256()
    with open(path, "rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


if __name__ == "__main__":
    main()
