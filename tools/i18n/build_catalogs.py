"""Builds the string catalogs from tools/i18n/keys.json (exported by CI) and the part*.tsv translations.
Run: python3 tools/i18n/build_catalogs.py   (fails loudly on missing keys or placeholder mismatches)"""
import json, re, glob, os, sys
ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
LANGS = ["es", "pt-BR", "hi", "ta", "ml", "id", "ar"]
PH = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f|%)")
NO_TRANSLATE = {"", "%lld", "0", "%lld%%", "CleanOrbit", "CleanOrbit Pro", "· %lld🔥"}

T = {}
for path in sorted(glob.glob(os.path.join(os.path.dirname(__file__), "part*.tsv"))):
    for line in open(path, encoding="utf-8"):
        if not line.strip() or line.startswith("#"):
            continue
        cols = line.rstrip("\n").split("\t")
        if len(cols) != 1 + len(LANGS):
            sys.exit(f"{os.path.basename(path)}: wrong column count for {cols[0]!r}: {len(cols)}")
        T[cols[0]] = cols[1:]

def check(key, value, lang):
    if sorted(PH.findall(key)) != sorted(PH.findall(value)) or PH.findall(key) != PH.findall(value):
        sys.exit(f"placeholder mismatch [{lang}] {key!r} -> {value!r}")

def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}

keys = json.load(open(os.path.join(os.path.dirname(__file__), "keys.json"), encoding="utf-8"))
strings, missing = {}, []
for key, _ in keys["Shared/Localizable.xcstrings"]:
    if key in NO_TRANSLATE:
        strings[key] = {"shouldTranslate": False}
        continue
    if key not in T:
        missing.append(key); continue
    locs = {}
    for lang, val in zip(LANGS, T[key]):
        check(key, val, lang); locs[lang] = unit(val)
    strings[key] = {"localizations": locs}
if missing:
    sys.exit("missing translations:\n" + "\n".join(missing))
extra = set(T) - {k for k, _ in keys["Shared/Localizable.xcstrings"]}
if extra:
    print("note: unused translations:", sorted(extra))

def write(rel, data):
    with open(os.path.join(ROOT, rel), "w", encoding="utf-8") as f:
        json.dump({"sourceLanguage": "en", "strings": data, "version": "1.0"}, f, ensure_ascii=False, indent=2, sort_keys=True)
        f.write("\n")

write("Shared/Localizable.xcstrings", strings)

PERM = {
    "NSPhotoLibraryUsageDescription": [
        "CleanOrbit revisa tus fotos y videos en tu iPhone para encontrar duplicados, fotos borrosas, capturas y videos grandes que puedes eliminar. Nada sale de tu teléfono.",
        "O CleanOrbit analisa suas fotos e vídeos no iPhone para achar duplicatas, fotos desfocadas, capturas e vídeos grandes que você pode remover. Nada sai do seu telefone.",
        "CleanOrbit आपके iPhone पर फ़ोटो और वीडियो देखकर डुप्लिकेट, धुंधली फ़ोटो, स्क्रीनशॉट और बड़े वीडियो ढूंढता है जिन्हें आप हटा सकते हैं। कुछ भी आपके फ़ोन से बाहर नहीं जाता।",
        "நீங்கள் நீக்கக்கூடிய நகல்கள், மங்கலான படங்கள், ஸ்கிரீன்ஷாட்கள், பெரிய வீடியோக்களைக் கண்டறிய CleanOrbit உங்கள் iPhone-இல் உள்ள படங்களையும் வீடியோக்களையும் பார்க்கிறது. எதுவும் உங்கள் போனை விட்டு வெளியே போகாது.",
        "നിങ്ങൾക്ക് നീക്കാവുന്ന ഡ്യൂപ്ലിക്കേറ്റുകൾ, മങ്ങിയ ഫോട്ടോകൾ, സ്ക്രീൻഷോട്ടുകൾ, വലിയ വീഡിയോകൾ എന്നിവ കണ്ടെത്താൻ CleanOrbit നിങ്ങളുടെ iPhone-ലെ ഫോട്ടോകളും വീഡിയോകളും നോക്കുന്നു. ഒന്നും നിങ്ങളുടെ ഫോണിൽ നിന്ന് പുറത്തുപോകില്ല.",
        "CleanOrbit memeriksa foto dan video di iPhone Anda untuk menemukan duplikat, foto buram, tangkapan layar, dan video besar yang bisa dihapus. Tidak ada yang keluar dari ponsel Anda.",
        "يفحص CleanOrbit صورك وفيديوهاتك على جهازك ليجد المكررات والصور الضبابية ولقطات الشاشة والفيديوهات الكبيرة التي يمكنك حذفها. لا يغادر أي شيء هاتفك."],
    "NSPhotoLibraryAddUsageDescription": [
        "CleanOrbit guarda en tu fototeca la copia más pequeña del video o la foto que elijas comprimir.",
        "O CleanOrbit salva na sua fototeca a cópia menor do vídeo ou da foto que você escolher comprimir.",
        "आप जिस वीडियो या फ़ोटो को कंप्रेस करना चुनते हैं, उसकी छोटी कॉपी CleanOrbit आपकी लाइब्रेरी में सेव करता है।",
        "நீங்கள் சுருக்கத் தேர்ந்தெடுக்கும் வீடியோ அல்லது படத்தின் சிறிய நகலை CleanOrbit உங்கள் நூலகத்தில் சேமிக்கிறது.",
        "നിങ്ങൾ കംപ്രസ് ചെയ്യാൻ തിരഞ്ഞെടുക്കുന്ന വീഡിയോയുടെയോ ഫോട്ടോയുടെയോ ചെറിയ പകർപ്പ് CleanOrbit നിങ്ങളുടെ ലൈബ്രറിയിൽ സേവ് ചെയ്യുന്നു.",
        "CleanOrbit menyimpan salinan lebih kecil dari video atau foto yang Anda pilih untuk dikompres ke galeri Anda.",
        "يحفظ CleanOrbit في مكتبتك نسخة أصغر من الفيديو أو الصورة التي تختار ضغطها."],
}
info = {"CFBundleDisplayName": {"shouldTranslate": False}, "CFBundleName": {"shouldTranslate": False}}
for k, vals in PERM.items():
    info[k] = {"localizations": {lang: unit(v) for lang, v in zip(LANGS, vals)}}
write("CleanOrbit/InfoPlist.xcstrings", info)

PHRASES = {
    "Clean my ${target} with ${applicationName}": [
        "Limpiar mis ${target} con ${applicationName}", "Limpar minhas ${target} com ${applicationName}",
        "${applicationName} से मेरे ${target} साफ़ करो", "${applicationName} மூலம் என் ${target} சுத்தம் செய்",
        "${applicationName} ഉപയോഗിച്ച് എന്റെ ${target} വൃത്തിയാക്കുക", "Bersihkan ${target} saya dengan ${applicationName}",
        "نظّف ${target} باستخدام ${applicationName}"],
    "Clean my photos with ${applicationName}": [
        "Limpiar mis fotos con ${applicationName}", "Limpar minhas fotos com ${applicationName}",
        "${applicationName} से मेरी फ़ोटो साफ़ करो", "${applicationName} மூலம் என் படங்களைச் சுத்தம் செய்",
        "${applicationName} ഉപയോഗിച്ച് എന്റെ ഫോട്ടോകൾ വൃത്തിയാക്കുക", "Bersihkan foto saya dengan ${applicationName}",
        "نظّف صوري باستخدام ${applicationName}"],
    "Free up space with ${applicationName}": [
        "Liberar espacio con ${applicationName}", "Liberar espaço com ${applicationName}",
        "${applicationName} से जगह खाली करो", "${applicationName} மூலம் இடத்தைக் காலி செய்",
        "${applicationName} ഉപയോഗിച്ച് സ്ഥലം ഒഴിവാക്കുക", "Kosongkan ruang dengan ${applicationName}",
        "وفّر المساحة باستخدام ${applicationName}"],
    "Show my ${target} in ${applicationName}": [
        "Mostrar mis ${target} en ${applicationName}", "Mostrar minhas ${target} no ${applicationName}",
        "${applicationName} में मेरे ${target} दिखाओ", "${applicationName}-இல் என் ${target} காட்டு",
        "${applicationName}-ൽ എന്റെ ${target} കാണിക്കുക", "Tampilkan ${target} saya di ${applicationName}",
        "اعرض ${target} في ${applicationName}"],
}
sc = {}
for k, vals in PHRASES.items():
    for v in vals:
        assert "${applicationName}" in v and (("${target}" in v) == ("${target}" in k)), (k, v)
    sc[k] = {"localizations": {lang: {"stringSet": {"state": "translated", "values": [v]}} for lang, v in zip(LANGS, vals)}}
write("CleanOrbit/AppShortcuts.xcstrings", sc)
print("catalogs written:", len(strings), "strings,", len(info), "Info.plist keys,", len(sc), "Siri phrases")
