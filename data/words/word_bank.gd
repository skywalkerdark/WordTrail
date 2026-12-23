extends RefCounted

enum Mode { UKRAINIAN, ROMANIAN }
const ROMANIAN = preload("res://data/words/romanian_bank.gd")

const ALPHABET := "АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ"
const WORDS: Array[String] = [
	"ВЕСЕЛКА", "МЕТЕЛИК", "СОНЕЧКО", "КВІТКА", "ХМАРИНКА",
	"ПОЛУНИЦЯ", "МАЛИНА", "ЯБЛУКО", "КНИЖКА", "ШКОЛА",
	"ПОДРУГА", "РОДИНА", "КОШЕНЯ", "ЦУЦЕНЯ", "ЛИСИЧКА",
	"ЗІРОЧКА", "ЇЖАЧОК", "ЄНОТ", "ҐУДЗИК", "МАЛЮНОК",
	"СНІЖИНКА", "СОНЯШНИК", "ГОЙДАЛКА", "ЛЯЛЬКА", "МРІЯ",
	"ПАРАСОЛЬКА", "ЧЕРЕШНЯ", "ЦУКЕРКА", "ДОЛОНЬКА", "СТРУМОК",
	"БАНАН", "АПЕЛЬСИН", "ГРУША", "СЛИВА", "ПЕРСИК",
	"АБРИКОС", "ВИНОГРАД", "КАВУН", "ДИНЯ", "ОГІРОК",
	"МОРКВА", "ГАРБУЗ", "КАРТОПЛЯ", "ПОМИДОР", "КАПУСТА",
	"БІЛОЧКА", "ЗАЙЧИК", "ВЕДМЕДИК", "ЖИРАФА", "ПАПУГА",
	"ЛАСТІВКА", "ЛЕЛЕКА", "ГОРОБЕЦЬ", "КАЧЕНЯ", "КУРЧАТКО",
	"РИБКА", "ЧЕРЕПАХА", "ДЕЛЬФІН", "РАВЛИК", "БДЖІЛКА",
	"ОЛІВЕЦЬ", "ЗОШИТ", "ПЕНЗЛИК", "НОЖИЦІ", "ПЕНАЛ",
	"ПОДУШКА", "КОВДРА", "ЧАШКА", "ТАРІЛКА", "ЛОЖКА",
]


static func alphabet_for(mode: int) -> String:
	return ROMANIAN.ALPHABET if mode == Mode.ROMANIAN else ALPHABET


static func entries_for(mode: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if mode == Mode.ROMANIAN:
		for id in ROMANIAN.LEGACY_IDS:
			entries.append(ROMANIAN.entry(id).duplicate(true))
	else:
		for index in range(WORDS.size()):
			entries.append({"id": "uk_%02d" % index, "prompt": WORDS[index], "answer": WORDS[index]})
	return entries


static func count_for(mode: int) -> int:
	return ROMANIAN.LEGACY_IDS.size() if mode == Mode.ROMANIAN else WORDS.size()
