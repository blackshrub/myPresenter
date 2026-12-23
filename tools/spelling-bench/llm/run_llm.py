"""Run a local model (Ollama on this server) as a proofreader over a JSON array of {"id","text"}.
Usage: python3 -I run_llm.py <model> <items.json> <out.jsonl> [ollama url]
Library text never leaves this machine: the URL must be localhost."""
import json, sys, time, urllib.request, concurrent.futures as cf

PROMPT = """Anda pemeriksa ejaan untuk slide gereja berbahasa Indonesia (EYD V, KBBI).
Perbaiki hanya kesalahan yang jelas. Aturan gereja:
- Kata ganti untuk Tuhan ditulis dengan tanda hubung dan huruf kapital: kasih-Mu, rahmat-Nya, nama-Ku.
- Elisi puitis dengan apostrof itu sengaja dan benar: s'mua, seb'lum, t'lah, 'kan, 'ku. Jangan diubah ke bentuk penuh. Elisi tanpa apostrof atau dengan apostrof di tempat salah boleh diperbaiki.
- Kata depan di/ke ditulis terpisah (di atas, di Kalvari, ke mana); awalan di- ditulis serangkai (disiksa, dipuji).
- Jangan ubah ejaan Alkitab TB seperti sorga, mujizat, nafas.
- Jangan ubah baris berbahasa Inggris, Latin atau Mandarin.
Jawab hanya JSON: {"koreksi": [{"salah": "<kata atau frasa persis dari teks>", "benar": "<perbaikan>", "jenis": "<singkat>"}]}. Jika tidak ada kesalahan: {"koreksi": []}."""

def ask(url, model, text):
    body = {"model": model, "stream": False, "think": False, "format": "json",
            "options": {"temperature": 0, "num_ctx": 4096},
            "messages": [{"role": "system", "content": PROMPT}, {"role": "user", "content": text}]}
    req = urllib.request.Request(url + "/api/chat", json.dumps(body).encode(), {"Content-Type": "application/json"})
    t = time.time()
    with urllib.request.urlopen(req, timeout=600) as r:
        d = json.load(r)
    content = d["message"]["content"]
    try:
        fixes = json.loads(content).get("koreksi", [])
    except Exception:
        fixes = [{"error": content[:200]}]
    return fixes, time.time() - t, d.get("eval_count", 0)

def main():
    model, items, out = sys.argv[1], json.load(open(sys.argv[2])), sys.argv[3]
    url = sys.argv[4] if len(sys.argv) > 4 else "http://127.0.0.1:11535"
    assert url.startswith(("http://127.0.0.1", "http://localhost")), "local models only"
    ask(url, model, "Tes.")  # load the model before timing
    t0 = time.time()
    with open(out, "w") as f, cf.ThreadPoolExecutor(4) as ex:
        for it, (fixes, secs, toks) in zip(items, ex.map(lambda it: ask(url, model, it["text"]), items)):
            f.write(json.dumps({"id": it["id"], "fixes": fixes, "secs": round(secs, 2), "tokens": toks}, ensure_ascii=False) + "\n")
    print(model, len(items), "items", round(time.time() - t0, 1), "s wall, 4 parallel")

if __name__ == "__main__":
    main()
