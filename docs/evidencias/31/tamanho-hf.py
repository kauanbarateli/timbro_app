import json, sys
required = {
 "parakeet-ultra-coreml": ["Preprocessor.mlmodelc","Encoder.mlmodelc","Decoder.mlmodelc","JointDecisionv3.mlmodelc"],
 "parakeet-ctc-110m-coreml": ["MelSpectrogram.mlmodelc","AudioEncoder.mlmodelc"],
}
total_dl = 0
for path in sys.argv[1:]:
    name = path.rsplit("/",1)[1].replace(".tree.json","")
    items = [i for i in json.load(open(path)) if i["type"]=="file"]
    size = lambda i: i.get("lfs",{}).get("size", i["size"])
    everything = sum(size(i) for i in items)
    bundles = required[name]
    picked = [i for i in items if any(i["path"].startswith(b+"/") for b in bundles) or ("/" not in i["path"] and (i["path"].endswith(".json") or i["path"].endswith(".txt")))]
    dl = sum(size(i) for i in picked)
    total_dl += dl
    print(f"{name}: repositorio inteiro {everything} B ({everything/1e6:.1f} MB), {len(items)} arquivos; o que o app baixa {dl} B ({dl/1e6:.1f} MB, {dl/1048576:.1f} MiB), {len(picked)} arquivos")
    tops = {}
    for i in items:
        top = i["path"].split("/")[0]
        tops[top] = tops.get(top,0)+size(i)
    for t,s in sorted(tops.items(), key=lambda kv:-kv[1]):
        mark = "*" if (t in bundles) or ("." in t and (t.endswith(".json") or t.endswith(".txt"))) else " "
        print(f"   {mark} {t}: {s} B ({s/1e6:.1f} MB)")
print(f"soma do que o app baixa (os dois): {total_dl} B ({total_dl/1e6:.1f} MB, {total_dl/1048576:.1f} MiB)")
