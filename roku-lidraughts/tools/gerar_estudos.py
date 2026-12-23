"""Lista de estudos por autor embutida no app (a API do lichess demora ~20 s para entregá-la).
O app mostra esta lista na hora e busca a atualizada em segundo plano.
Rodar: python3 tools/gerar_estudos.py"""
import json
import re
import urllib.request
from pathlib import Path

AUTHORS = ["lichess", "Bosburp", "NoseKnowsAll", "EricRosen"]
OUT = Path(__file__).resolve().parent.parent / "data" / "studies.json"
ROUNDS = re.compile(r"^(Round|Game|Board) \d+")

data = {}
for user in AUTHORS:
    req = urllib.request.Request(f"https://lichess.org/api/study/by/{user}", headers={"Accept": "application/x-ndjson"})
    studies = []
    with urllib.request.urlopen(req, timeout=120) as resp:
        for line in resp:
            if line.strip():
                d = json.loads(line)
                if not ROUNDS.match(d["name"]):
                    studies.append({"id": d["id"], "name": d["name"], "updatedAt": d.get("updatedAt")})
    data[user] = studies
    print(user, len(studies))
OUT.parent.mkdir(exist_ok=True)
OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")))
print("gravado em", OUT, OUT.stat().st_size, "bytes")
