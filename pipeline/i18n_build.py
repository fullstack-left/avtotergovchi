"""Game texts (three languages) -> game/data/i18n.json.

The settings, pause and loading screens came over from the avtodrom with
their texts (pipeline/i18n_base.json, kept by key prefix); this game's own
texts are in GAME below and win over the base.

    py pipeline/i18n_build.py
"""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "pipeline" / "i18n_base.json"
OUT = ROOT / "game" / "data" / "i18n.json"

KEEP_PREFIXES = ("set.", "safe.", "pause.", "load.", "hud.", "car.", "key.", "keys.", "menu.settings", "about.",
                 "lang.", "layout.", "common.")

# key: (uz_latn, uz_cyrl, ru)
GAME: dict[str, tuple[str, str, str]] = {
    "app.title": ("Avto Tergovchi", "Авто Терговчи", "Авто Терговчи"),
    "app.tagline": ("Navkent yo‘l-patrul xizmati", "Навкент йўл-патрул хизмати", "Дорожно-патрульная служба Навкента"),
    "load.world": ("Navkent uyg‘onmoqda…", "Навкент уйғонмоқда…", "Навкент просыпается…"),
    "load.first_android": ("Birinchi ishga tushish: telefon grafikani tayyorlamoqda (30 soniyagacha). Keyingi safar tez ochiladi",
                           "Биринчи ишга тушиш: телефон графикани тайёрламоқда (30 сониягача). Кейинги сафар тез очилади",
                           "Первый запуск: телефон готовит графику (до 30 секунд). В следующий раз откроется быстро"),
    "load.patrol": ("Patrulga chiqilmoqda…", "Патрулга чиқилмоқда…", "Выезд на патруль…"),
    "load.menu": ("Bo‘limga qaytilmoqda…", "Бўлимга қайтилмоқда…", "Возврат в отдел…"),
    "load.tip1": ("Maslahat: to‘xtatishdan oldin buzilishni qayd eting — dalilsiz jazo yo‘q",
                  "Маслаҳат: тўхтатишдан олдин бузилишни қайд этинг — далилсиз жазо йўқ",
                  "Совет: зафиксируйте нарушение до остановки — без доказательства нет наказания"),
    "load.tip2": ("Maslahat: xavfli ta’qibni to‘xtatish — mag‘lubiyat emas, to‘g‘ri qaror",
                  "Маслаҳат: хавфли таъқибни тўхтатиш — мағлубият эмас, тўғри қарор",
                  "Совет: прекратить опасную погоню — не поражение, а верное решение"),
    "load.tip3": ("Maslahat: tormoz izining uzunligi tezlikni aytib beradi",
                  "Маслаҳат: тормоз изининг узунлиги тезликни айтиб беради",
                  "Совет: длина тормозного следа подскажет скорость"),
    "load.tip4": ("Maslahat: guvoh adashadi, tormoz izi adashmaydi",
                  "Маслаҳат: гувоҳ адашади, тормоз изи адашмайди",
                  "Совет: свидетель ошибается, тормозной след — нет"),
    "menu.patrol": ("Patrulga chiqish", "Патрулга чиқиш", "Выйти на патруль"),
    "menu.patrol_sub": ("Eski shahar · kunduzgi navbat", "Эски шаҳар · кундузги навбат", "Старый город · дневная смена"),
    "menu.free": ("Erkin haydash", "Эркин ҳайдаш", "Свободная езда"),
    "menu.free_sub": ("Shaharni o‘rganing", "Шаҳарни ўрганинг", "Изучите город"),
    "menu.settings": ("Sozlamalar", "Созламалар", "Настройки"),
    "menu.quit": ("Chiqish", "Чиқиш", "Выход"),
    "menu.version": ("Versiya {0} · erta sinov", "Версия {0} · эрта синов", "Версия {0} · ранний тест"),
    "hud.siren": ("Sirena", "Сирена", "Сирена"),
    "hud.beacon": ("Chiroq", "Чироқ", "Маячок"),
    "hud.record": ("Qayd", "Қайд", "Фикс."),
    "hud.street": ("{0}", "{0}", "{0}"),
    "hud.limit": ("{0} km/soat", "{0} км/соат", "{0} км/ч"),
    "hud.shift": ("Navbat", "Навбат", "Смена"),
    "hud.discipline": ("Intizom", "Интизом", "Дисциплина"),
    "hud.beacon_on": ("Maxsus signal yoqildi", "Махсус сигнал ёқилди", "Спецсигнал включён"),
    "hud.speeding_self": ("Tezlikni oshirdingiz: {0} km/soat", "Тезликни оширдингиз: {0} км/соат",
                          "Вы превысили скорость: {0} км/ч"),
    "hud.red_self": ("Qizil chiroqda o‘tdingiz", "Қизил чироқда ўтдингиз", "Вы проехали на красный"),
    "hud.hit": ("To‘qnashuv! Intizom −{0}", "Тўқнашув! Интизом −{0}", "Столкновение! Дисциплина −{0}"),
    "hud.quality_lowered": ("Grafika sifati pasaytirildi", "Графика сифати пасайтирилди", "Качество графики снижено"),
    # The traffic's vehicle kinds (TrafficSystem.MODELS; sedan and furgon are in i18n_patrol.py).
    "kind.mikroavtobus": ("mikroavtobus", "микроавтобус", "микроавтобус"),
    "kind.xetchbek": ("xetchbek", "хетчбек", "хэтчбек"),
    "kind.avtobus": ("avtobus", "автобус", "автобус"),
    "kind.yuk_mashinasi": ("yuk mashinasi", "юк машинаси", "грузовик"),
    "kind.traktor": ("traktor", "трактор", "трактор"),
    "kind.evakuator": ("evakuator", "эвакуатор", "эвакуатор"),
}


def _typography(s: str) -> str:
    """o' / g' -> o‘ / g‘, other apostrophes -> ’ (as Loc.uz_typography)."""
    for a, b in (("o'", "o‘"), ("O'", "O‘"), ("g'", "g‘"), ("G'", "G‘")):
        s = s.replace(a, b)
    return s.replace("'", "’")


def main() -> None:
    base = json.loads(BASE.read_text(encoding="utf-8"))
    out = {k: v for k, v in base.items() if k.startswith(KEEP_PREFIXES)}
    for k, (lat, cyr, ru) in GAME.items():
        out[k] = {"uz_latn": lat, "uz_cyrl": cyr, "ru": ru}
    import sys
    sys.path.insert(0, str(ROOT / "pipeline"))
    from i18n_patrol import PATROL
    for k, (lat, cyr, ru) in PATROL.items():
        out[k] = {"uz_latn": _typography(lat), "uz_cyrl": cyr, "ru": ru}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, ensure_ascii=False, indent=1, sort_keys=True), encoding="utf-8")
    print(f"wrote {OUT}: {len(out)} keys")


if __name__ == "__main__":
    main()
