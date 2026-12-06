#!/usr/bin/env python3
"""Build a new Relate bundle with current SlaveVoyages exports added safely.

The existing canonical bundle is cloned and never modified. All supplemental
records are kept under ArchiveNode, with explicit-ID relationships only.
"""
import argparse
import csv
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
import unicodedata

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ARCHIVE = os.path.join(ROOT, "data", "source_archive", "slavevoyages")
BASE_DB = os.path.join(ROOT, "data", "slavery_archives.rl")
DEFAULT_OUTPUT = os.path.join(ROOT, "data", "slavery_archives_enriched.rl")


def chunks(iterable, size):
    batch = []
    for item in iterable:
        batch.append(item)
        if len(batch) >= size:
            yield batch
            batch = []
    if batch:
        yield batch


def write_csv(path, headers, rows):
    with open(path, "w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=headers, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def load_rows(path, encoding="utf-8-sig"):
    with open(path, encoding=encoding, newline="") as stream:
        return list(csv.DictReader(stream))


def source_records():
    voyages = {}
    for dataset, filename in [
        ("trans-atlantic", "trans-atlantic-current-export.csv"),
        ("intra-american", "intra-american-current-export.csv"),
    ]:
        for row in load_rows(os.path.join(ARCHIVE, filename)):
            rid = (row.get("Voyage ID") or "").strip()
            if rid and rid not in {"0", "0.0"}:
                voyages[(dataset, rid)] = row
    people = {}
    for row in load_rows(os.path.join(ARCHIVE, "AfricanNamesDatabase.csv")):
        rid = (row.get("id") or "").strip()
        if rid:
            people[rid] = row
    ports = {}
    port_path = os.path.join(ROOT, "data", "slave-voyages-ports.csv")
    catalog = {}
    if os.path.isfile(port_path):
        for row in load_rows(port_path):
            name = (row.get("port") or "").strip()
            try:
                lat, lon = float(row.get("lat") or 0), float(row.get("long") or 0)
            except ValueError:
                lat, lon = 0.0, 0.0
            if name and (lat != 0 or lon != 0):
                catalog.setdefault(normalize_place(name), []).append({"id": (row.get("port_id") or "").strip(), "name": name, "lat": lat, "lon": lon})
    aliases = {
        "la havane": "havana", "luanda": "st paul de loanda", "sao paulo de luanda": "st paul de loanda",
        "salvador da bahia": "bahia", "ouidah": "whydah", "cap haitien": "cap francais",
    }
    for alias, target in aliases.items():
        candidates = catalog.get(normalize_place(target), [])
        if len(candidates) == 1:
            catalog.setdefault(normalize_place(alias), []).append(candidates[0])
    ports = {key: values[0] for key, values in catalog.items() if len(values) == 1}
    return voyages, people, ports


def normalize_place(value):
    normalized = unicodedata.normalize("NFKD", value.casefold())
    ascii_value = "".join(char for char in normalized if not unicodedata.combining(char))
    return "".join(char for char in ascii_value if char.isalnum())


def human_node_name(node, voyages, people):
    kind = node.get("type", "")
    rid = node.get("record_id", "")
    if kind == "voyage":
        row = voyages.get((node.get("dataset", ""), rid), {})
        vessel = (row.get("Name of vessel") or "").strip()
        year = (row.get("Year arrived with captives") or "").strip().removesuffix(".0")
        scope = "transatlantique" if node.get("dataset") == "trans-atlantic" else "intra-américain"
        if vessel in {"", "0", "0.0", "--"}:
            vessel = "Navire sans nom consigné"
        suffix = f" · {year}" if year not in {"", "0"} else ""
        return f"{vessel}{suffix} · {scope} #{rid}"
    if kind == "documented_person":
        row = people.get(rid, {})
        return (row.get("name") or node.get("label") or rid).strip()
    return (node.get("label") or rid).strip()


def prepare_import_files(work_dir, node_chunk=1000, edge_chunk=5000):
    voyages, people, ports = source_records()
    node_headers = ["id", "kind", "name", "dataset", "record_id", "identity_status", "identity_basis", "source_field", "source_file", "attributes_json", "latitude", "longitude", "coordinate_basis", "catalog_port_id", "recorded_year", "vessel_name", "embarked", "disembarked"]
    edge_headers = ["from_id", "to_id", "kind", "role", "imputed_variable", "join_basis", "resolved_in_current_export", "recorded_year", "recorded_ship_name"]
    node_files, edge_files = [], []
    node_count = edge_count = 0
    nodes_path = os.path.join(ARCHIVE, "structured", "nodes.jsonl")
    with open(nodes_path, encoding="utf-8") as stream:
        records = (json.loads(line) for line in stream if line.strip())
        for index, batch in enumerate(chunks(records, node_chunk)):
            node_count += len(batch)
            out = []
            for node in batch:
                kind = node.get("type", "record")
                dataset = node.get("dataset", "")
                rid = node.get("record_id", "")
                attrs = {}
                if kind == "voyage":
                    attrs["source_record"] = voyages.get((dataset, rid), {})
                    attrs["imputed_variable_labels"] = [k for k in attrs["source_record"] if "(imp)" in k.casefold()]
                elif kind == "documented_person":
                    attrs["source_record"] = people.get(rid, {})
                elif node.get("label"):
                    attrs["recorded_label"] = node["label"]
                label = (node.get("label") or "").strip()
                port = ports.get(normalize_place(label)) if kind == "place_mention" else None
                source_record = attrs.get("source_record", {})
                year = ""
                vessel = ""
                embarked = ""
                disembarked = ""
                if kind == "voyage":
                    year = (source_record.get("Year arrived with captives") or "").strip()
                    vessel = (source_record.get("Name of vessel") or "").strip()
                    embarked = (source_record.get("Total embarked (IMP)") or "").strip()
                    disembarked = (source_record.get("Total disembarked (IMP)") or "").strip()
                elif kind == "documented_person":
                    source_record = people.get(rid, {})
                    year = (source_record.get("datearr") or "").strip()
                    vessel = (source_record.get("shipname") or "").strip()
                out.append({
                    "id": node["id"], "kind": kind, "name": human_node_name(node, voyages, people),
                    "dataset": dataset, "record_id": rid,
                    "identity_status": node.get("identity_status", ""),
                    "identity_basis": node.get("identity_basis", ""),
                    "source_field": node.get("source_field", ""),
                    "source_file": node.get("source_file", ""),
                    "attributes_json": json.dumps(attrs, ensure_ascii=False, separators=(",", ":")),
                    "latitude": str(port["lat"]) if port else "",
                    "longitude": str(port["lon"]) if port else "",
                    "coordinate_basis": "SlaveVoyages port catalogue; unique exact label after accent and punctuation normalization" if port else "",
                    "catalog_port_id": port["id"] if port else "",
                    "recorded_year": year,
                    "vessel_name": vessel if vessel not in {"0", "0.0", "--"} else "",
                    "embarked": embarked if embarked not in {"0", "0.0", "--"} else "",
                    "disembarked": disembarked if disembarked not in {"0", "0.0", "--"} else "",
                })
            name = f"archive_nodes_{index:04d}.csv"
            write_csv(os.path.join(work_dir, name), node_headers, out)
            node_files.append(name)

    edges_path = os.path.join(ARCHIVE, "structured", "relationships.jsonl")
    with open(edges_path, encoding="utf-8") as stream:
        records = (json.loads(line) for line in stream if line.strip())
        for index, batch in enumerate(chunks(records, edge_chunk)):
            edge_count += len(batch)
            out = [{
                "from_id": edge.get("from", ""), "to_id": edge.get("to", ""),
                "kind": edge.get("type", "recorded_link"), "role": edge.get("role", ""),
                "imputed_variable": str(bool(edge.get("imputed_variable", False))).lower(),
                "join_basis": edge.get("join_basis", ""),
                "resolved_in_current_export": str(bool(edge.get("resolved_in_current_export", True))).lower(),
                "recorded_year": edge.get("recorded_year", ""),
                "recorded_ship_name": edge.get("recorded_ship_name", ""),
            } for edge in batch]
            name = f"archive_edges_{index:04d}.csv"
            write_csv(os.path.join(work_dir, name), edge_headers, out)
            edge_files.append(name)

    statements = []
    for name in node_files:
        statements.append(
            f"LOAD CSV WITH HEADERS FROM 'file:///{name}' AS row "
            "CREATE (:ArchiveNode {id: row.id, kind: row.kind, name: row.name, "
            "dataset: row.dataset, recordId: row.record_id, identityStatus: row.identity_status, "
            "identityBasis: row.identity_basis, sourceField: row.source_field, "
            "sourceFile: row.source_file, attributesJson: row.attributes_json, "
            "latitude: row.latitude, longitude: row.longitude, coordinateBasis: row.coordinate_basis, "
            "catalogPortId: row.catalog_port_id, recordedYear: row.recorded_year, vesselName: row.vessel_name, "
            "embarked: row.embarked, disembarked: row.disembarked})"
        )
    for name in edge_files:
        statements.append(
            f"LOAD CSV WITH HEADERS FROM 'file:///{name}' AS row "
            "MATCH (source:ArchiveNode {id: row.from_id}), (target:ArchiveNode {id: row.to_id}) "
            "CREATE (source)-[:ARCHIVE_LINK {kind: row.kind, role: row.role, "
            "imputedVariable: row.imputed_variable, joinBasis: row.join_basis, "
            "resolvedInCurrentExport: row.resolved_in_current_export, recordedYear: row.recorded_year, "
            "recordedShipName: row.recorded_ship_name}]->(target)"
        )
    statements.extend([
        "CREATE INDEX archive_node_id IF NOT EXISTS FOR (n:ArchiveNode) ON (n.id)",
        "CREATE FULLTEXT INDEX archive_node_fts IF NOT EXISTS FOR (n:ArchiveNode) ON EACH [n.name, n.kind, n.dataset, n.recordId]",
        "MATCH (v:Voyage) WITH v "
        "MATCH (r:ArchiveNode {id: 'voyage:trans-atlantic:' + toString(v.voyageId)}) "
        "CREATE (v)-[:SAME_ARCHIVAL_RECORD {basis: 'same SlaveVoyages corpus and explicit voyage ID'}]->(r)",
        "MATCH (p:Person) WITH p "
        "MATCH (r:ArchiveNode {id: 'person:african-origins:' + replace(p.personId, 'p_an_', '')}) "
        "CREATE (p)-[:SAME_ARCHIVAL_RECORD {basis: 'same African Origins record ID'}]->(r)",
    ])
    with open(os.path.join(work_dir, "import.cypher"), "w", encoding="utf-8") as output:
        output.write(";\n".join(statements) + ";\n")
    return {"node_files": len(node_files), "edge_files": len(edge_files), "nodes": node_count, "edges": edge_count}


def run(args):
    relate = shutil.which("relate") or os.path.expanduser("~/.local/bin/relate")
    if not os.path.isfile(relate):
        raise RuntimeError("L’outil Relate n’est pas disponible sur cet ordinateur.")
    if not os.path.isfile(args.source):
        raise RuntimeError(f"Base source introuvable: {args.source}")
    output = os.path.abspath(args.output)
    if os.path.exists(output):
        raise RuntimeError(f"Le fichier de sortie existe déjà; rien n’a été remplacé: {output}")
    with tempfile.TemporaryDirectory(prefix="relateverify-archive-") as temp:
        load_dir = os.path.join(temp, "csv")
        os.makedirs(load_dir)
        details = prepare_import_files(load_dir)
        working_db = os.path.join(temp, "working_store")
        clone = subprocess.run([relate, "clone", os.path.abspath(args.source), working_db], capture_output=True, text=True)
        if clone.returncode:
            raise RuntimeError(f"Impossible de cloner la base source: {clone.stderr[-1600:]}")
        env = os.environ.copy()
        env["DO_NOT_TRACK"] = "1"
        with open(os.path.join(load_dir, "import.cypher"), encoding="utf-8") as script:
            imported = subprocess.run(
                [relate, "query", "--database", working_db, "--load-csv-dir", load_dir, "--no-safe"],
                stdin=script, capture_output=True, text=True, env=env, timeout=7200,
            )
        if imported.returncode:
            raise RuntimeError(f"L’import des archives a échoué: {imported.stderr[-2400:]}\n{imported.stdout[-1200:]}")
        check = subprocess.run(
            [relate, "--database", working_db, "--json", "-c", "MATCH (n:ArchiveNode) RETURN count(n) AS count"],
            capture_output=True, text=True, env=env,
        )
        if check.returncode or '"count":0' in check.stdout.replace(" ", ""):
            raise RuntimeError(f"Aucun nœud d’archive n’a été écrit dans la copie: {check.stderr[-1200:]} {check.stdout[-1200:]}")
        final_clone = subprocess.run([relate, "clone", working_db, output], capture_output=True, text=True)
        if final_clone.returncode:
            raise RuntimeError(f"La création du bundle enrichi a échoué: {final_clone.stderr[-1600:]}")
    info = subprocess.run([relate, "info", "-d", output], capture_output=True, text=True)
    if info.returncode:
        raise RuntimeError(f"Le bundle enrichi n’a pas passé la vérification de lecture: {info.stderr[-1600:]}")
    with open(os.path.join(ARCHIVE, "structured", "manifest.json"), encoding="utf-8") as stream:
        archive_manifest = json.load(stream)
    counts = archive_manifest.get("counts", {})
    details.update({
        "archive_nodes_expected": details["nodes"],
        "archive_edges_expected": counts.get("mention_edges", 0) + counts.get("source_and_attribution_edges", 0) + counts.get("african_origins_voyage_links", 0),
        "output": os.path.basename(output),
        "base_database_unchanged": os.path.abspath(args.source) != output,
    })
    archive_manifest["application_bundle"] = details
    archive_manifest["application_bundle"]["relate_info"] = info.stdout
    with open(os.path.join(ARCHIVE, "structured", "manifest.json"), "w", encoding="utf-8") as stream:
        json.dump(archive_manifest, stream, ensure_ascii=False, indent=2)
    print(info.stdout)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", default=BASE_DB)
    parser.add_argument("--output", default=DEFAULT_OUTPUT)
    run(parser.parse_args())
