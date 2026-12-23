extends RefCounted
## Ten graded modules; stable IDs also identify offline pronunciation recordings.
const FIRST_WORD_SECONDS := 300.0
const LAST_WORD_SECONDS := 60.0
const FIRST_WORD_POINTS := 5.0
const LAST_WORD_POINTS := 25.0
# Retain the original catalog for saved sessions from before the module course.
const LEGACY_IDS: Array[String] = ["ro_dog", "ro_cat", "ro_fox", "ro_rabbit", "ro_hedgehog", "ro_mouse", "ro_bear", "ro_horse", "ro_cow", "ro_duck", "ro_hen", "ro_fish", "ro_bee", "ro_butterfly", "ro_ant", "ro_tree", "ro_flower", "ro_grass", "ro_forest", "ro_leaf", "ro_sun", "ro_moon", "ro_star", "ro_sky", "ro_cloud", "ro_rain", "ro_snow", "ro_rainbow", "ro_water", "ro_river", "ro_sea", "ro_mountain", "ro_apple", "ro_pear", "ro_plum", "ro_strawberry", "ro_raspberry", "ro_grapes", "ro_banana", "ro_orange", "ro_carrot", "ro_tomato", "ro_cucumber", "ro_potato", "ro_bread", "ro_milk", "ro_cheese", "ro_egg", "ro_ice_cream", "ro_book", "ro_school", "ro_notebook", "ro_pencil", "ro_pen", "ro_doll", "ro_ball", "ro_house", "ro_door", "ro_window", "ro_table"]
const ALPHABET := "AĂÂBCDEFGHIÎJKLMNOPQRSȘTȚUVWXYZ"
const ENTRIES: Array[Dictionary] = [
	{"id":"ro_egg","prompt":"ЯЙЦЕ","answer":"OU"},
	{"id":"ro_pen","prompt":"РУЧКА","answer":"PIX"},
	{"id":"ro_course_01_03","prompt":"РІК","answer":"AN"},
	{"id":"ro_course_01_04","prompt":"НІС","answer":"NAS"},
	{"id":"ro_course_01_05","prompt":"МІШОК","answer":"SAC"},
	{"id":"ro_course_01_06","prompt":"ЛІЖКО","answer":"PAT"},
	{"id":"ro_course_01_07","prompt":"ГОЛОВА","answer":"CAP"},
	{"id":"ro_horse","prompt":"КІНЬ","answer":"CAL"},
	{"id":"ro_cloud","prompt":"ХМАРА","answer":"NOR"},
	{"id":"ro_sky","prompt":"НЕБО","answer":"CER"},
	{"id":"ro_bear","prompt":"ВЕДМІДЬ","answer":"URS"},
	{"id":"ro_course_02_02","prompt":"ЛЕВ","answer":"LEU"},
	{"id":"ro_course_02_03","prompt":"ВОВК","answer":"LUP"},
	{"id":"ro_course_02_04","prompt":"ПОСУДИНА","answer":"VAS"},
	{"id":"ro_course_02_05","prompt":"МІСТ","answer":"POD"},
	{"id":"ro_course_02_06","prompt":"ОЗЕРО","answer":"LAC"},
	{"id":"ro_course_02_07","prompt":"БЕРЕГ","answer":"MAL"},
	{"id":"ro_course_02_08","prompt":"МУР","answer":"ZID"},
	{"id":"ro_course_02_09","prompt":"ПАРК","answer":"PARC"},
	{"id":"ro_course_02_10","prompt":"ПОЇЗД","answer":"TREN"},
	{"id":"ro_sea","prompt":"МОРЕ","answer":"MARE"},
	{"id":"ro_milk","prompt":"МОЛОКО","answer":"LAPTE"},
	{"id":"ro_book","prompt":"КНИГА","answer":"CARTE"},
	{"id":"ro_tree","prompt":"ДЕРЕВО","answer":"COPAC"},
	{"id":"ro_fox","prompt":"ЛИСИЦЯ","answer":"VULPE"},
	{"id":"ro_mountain","prompt":"ГОРА","answer":"MUNTE"},
	{"id":"ro_ball","prompt":"М’ЯЧ","answer":"MINGE"},
	{"id":"ro_course_03_08","prompt":"РОБОТ","answer":"ROBOT"},
	{"id":"ro_course_03_09","prompt":"ЛІТАК","answer":"AVION"},
	{"id":"ro_course_03_10","prompt":"ПОВІТРЯНА КУЛЯ","answer":"BALON"},
	{"id":"ro_water","prompt":"ВОДА","answer":"APĂ"},
	{"id":"ro_apple","prompt":"ЯБЛУКО","answer":"MĂR"},
	{"id":"ro_river","prompt":"РІЧКА","answer":"RÂU"},
	{"id":"ro_door","prompt":"ДВЕРІ","answer":"UȘĂ"},
	{"id":"ro_house","prompt":"БУДИНОК","answer":"CASĂ"},
	{"id":"ro_table","prompt":"СТІЛ","answer":"MASĂ"},
	{"id":"ro_moon","prompt":"МІСЯЦЬ","answer":"LUNĂ"},
	{"id":"ro_cow","prompt":"КОРОВА","answer":"VACĂ"},
	{"id":"ro_pear","prompt":"ГРУША","answer":"PARĂ"},
	{"id":"ro_duck","prompt":"КАЧКА","answer":"RAȚĂ"},
	{"id":"ro_sun","prompt":"СОНЦЕ","answer":"SOARE"},
	{"id":"ro_flower","prompt":"КВІТКА","answer":"FLOARE"},
	{"id":"ro_grass","prompt":"ТРАВА","answer":"IARBĂ"},
	{"id":"ro_star","prompt":"ЗІРКА","answer":"STEA"},
	{"id":"ro_bread","prompt":"ХЛІБ","answer":"PÂINE"},
	{"id":"ro_dog","prompt":"СОБАКА","answer":"CÂINE"},
	{"id":"ro_fish","prompt":"РИБА","answer":"PEȘTE"},
	{"id":"ro_pencil","prompt":"ОЛІВЕЦЬ","answer":"CREION"},
	{"id":"ro_notebook","prompt":"ЗОШИТ","answer":"CAIET"},
	{"id":"ro_rain","prompt":"ДОЩ","answer":"PLOAIE"},
	{"id":"ro_cat","prompt":"КІТ","answer":"PISICĂ"},
	{"id":"ro_hedgehog","prompt":"ЇЖАК","answer":"ARICI"},
	{"id":"ro_bee","prompt":"БДЖОЛА","answer":"ALBINĂ"},
	{"id":"ro_forest","prompt":"ЛІС","answer":"PĂDURE"},
	{"id":"ro_leaf","prompt":"ЛИСТОК","answer":"FRUNZĂ"},
	{"id":"ro_snow","prompt":"СНІГ","answer":"ZĂPADĂ"},
	{"id":"ro_plum","prompt":"СЛИВА","answer":"PRUNĂ"},
	{"id":"ro_banana","prompt":"БАНАН","answer":"BANANĂ"},
	{"id":"ro_tomato","prompt":"ПОМІДОР","answer":"ROȘIE"},
	{"id":"ro_raspberry","prompt":"МАЛИНА","answer":"ZMEURĂ"},
	{"id":"ro_rabbit","prompt":"ЗАЄЦЬ","answer":"IEPURE"},
	{"id":"ro_hen","prompt":"КУРКА","answer":"GĂINĂ"},
	{"id":"ro_cheese","prompt":"СИР","answer":"BRÂNZĂ"},
	{"id":"ro_doll","prompt":"ЛЯЛЬКА","answer":"PĂPUȘĂ"},
	{"id":"ro_school","prompt":"ШКОЛА","answer":"ȘCOALĂ"},
	{"id":"ro_carrot","prompt":"МОРКВА","answer":"MORCOV"},
	{"id":"ro_potato","prompt":"КАРТОПЛЯ","answer":"CARTOF"},
	{"id":"ro_butterfly","prompt":"МЕТЕЛИК","answer":"FLUTURE"},
	{"id":"ro_ant","prompt":"МУРАХА","answer":"FURNICĂ"},
	{"id":"ro_mouse","prompt":"МИША","answer":"ȘOARECE"},
	{"id":"ro_grapes","prompt":"ВИНОГРАД","answer":"STRUGURI"},
	{"id":"ro_strawberry","prompt":"ПОЛУНИЦЯ","answer":"CĂPȘUNĂ"},
	{"id":"ro_orange","prompt":"АПЕЛЬСИН","answer":"PORTOCALĂ"},
	{"id":"ro_rainbow","prompt":"ВЕСЕЛКА","answer":"CURCUBEU"},
	{"id":"ro_window","prompt":"ВІКНО","answer":"FEREASTRĂ"},
	{"id":"ro_course_08_06","prompt":"ШКІЛЬНИЙ РЮКЗАК","answer":"GHIOZDAN"},
	{"id":"ro_course_08_07","prompt":"ЖОЛУДЬ","answer":"GHINDĂ"},
	{"id":"ro_course_08_08","prompt":"КЛЮЧ","answer":"CHEIE"},
	{"id":"ro_course_08_09","prompt":"ВУХО","answer":"URECHE"},
	{"id":"ro_course_08_10","prompt":"ОКУЛЯРИ","answer":"OCHELARI"},
	{"id":"ro_cucumber","prompt":"ОГІРОК","answer":"CASTRAVETE"},
	{"id":"ro_ice_cream","prompt":"МОРОЗИВО","answer":"ÎNGHEȚATĂ"},
	{"id":"ro_course_09_03","prompt":"БІБЛІОТЕКА","answer":"BIBLIOTECĂ"},
	{"id":"ro_course_09_04","prompt":"ВЕЛОСИПЕД","answer":"BICICLETĂ"},
	{"id":"ro_course_09_05","prompt":"ШОКОЛАД","answer":"CIOCOLATĂ"},
	{"id":"ro_course_09_06","prompt":"ЕКСКУРСІЯ","answer":"EXCURSIE"},
	{"id":"ro_course_09_07","prompt":"ІГРАШКА","answer":"JUCĂRIE"},
	{"id":"ro_course_09_08","prompt":"КУХНЯ","answer":"BUCĂTĂRIE"},
	{"id":"ro_course_09_09","prompt":"ЗАГАДКА","answer":"GHICITOARE"},
	{"id":"ro_course_09_10","prompt":"НАВЧАННЯ","answer":"ÎNVĂȚARE"},
	{"id":"ro_course_10_01","prompt":"СОЛОВЕЙ","answer":"PRIVIGHETOARE"},
	{"id":"ro_course_10_02","prompt":"ОБІЙМИ","answer":"ÎMBRĂȚIȘARE"},
	{"id":"ro_course_10_03","prompt":"ВЗУТТЯ","answer":"ÎNCĂLȚĂMINTE"},
	{"id":"ro_course_10_04","prompt":"ВЧИТЕЛЬКА","answer":"ÎNVĂȚĂTOARE"},
	{"id":"ro_course_10_05","prompt":"ДОГЛЯД","answer":"ÎNGRIJIRE"},
	{"id":"ro_course_10_06","prompt":"ДІЛЕННЯ","answer":"ÎMPĂRȚIRE"},
	{"id":"ro_course_10_07","prompt":"РОЗУМІННЯ","answer":"ÎNȚELEGERE"},
	{"id":"ro_course_10_08","prompt":"ПРИКРАШАННЯ","answer":"ÎNFRUMUSEȚARE"},
	{"id":"ro_course_10_09","prompt":"ОДУЖАННЯ","answer":"ÎNSĂNĂTOȘIRE"},
	{"id":"ro_course_10_10","prompt":"УЯВА","answer":"ÎNCHIPUIRE"},
]

const MODULES: Array[Dictionary] = [
	{"title":"Перші слова","description":"2–3 букви, прості звуки","words":["ro_egg","ro_pen","ro_course_01_03","ro_course_01_04","ro_course_01_05","ro_course_01_06","ro_course_01_07","ro_horse","ro_cloud","ro_sky"]},
	{"title":"Короткі відкриття","description":"Короткі слова та приголосні","words":["ro_bear","ro_course_02_02","ro_course_02_03","ro_course_02_04","ro_course_02_05","ro_course_02_06","ro_course_02_07","ro_course_02_08","ro_course_02_09","ro_course_02_10"]},
	{"title":"Знайомі речі","description":"Слова з кількох складів","words":["ro_sea","ro_milk","ro_book","ro_tree","ro_fox","ro_mountain","ro_ball","ro_course_03_08","ro_course_03_09","ro_course_03_10"]},
	{"title":"Букви з характером","description":"Знайомимося з Ă, Â, Ș, Ț","words":["ro_water","ro_apple","ro_river","ro_door","ro_house","ro_table","ro_moon","ro_cow","ro_pear","ro_duck"]},
	{"title":"Співучі поєднання","description":"Голосні поруч і нові звуки","words":["ro_sun","ro_flower","ro_grass","ro_star","ro_bread","ro_dog","ro_fish","ro_pencil","ro_notebook","ro_rain"]},
	{"title":"Барвистий світ","description":"Більше складів і діакритики","words":["ro_cat","ro_hedgehog","ro_bee","ro_forest","ro_leaf","ro_snow","ro_plum","ro_banana","ro_tomato","ro_raspberry"]},
	{"title":"Уважні дослідники","description":"Складніші сполучення букв","words":["ro_rabbit","ro_hen","ro_cheese","ro_doll","ro_school","ro_carrot","ro_potato","ro_butterfly","ro_ant","ro_mouse"]},
	{"title":"Секрети правопису","description":"Довші слова та che, chi, ghe, ghi","words":["ro_grapes","ro_strawberry","ro_orange","ro_rainbow","ro_window","ro_course_08_06","ro_course_08_07","ro_course_08_08","ro_course_08_09","ro_course_08_10"]},
	{"title":"Майстерня слів","description":"Довгі слова й кілька складних місць","words":["ro_cucumber","ro_ice_cream","ro_course_09_03","ro_course_09_04","ro_course_09_05","ro_course_09_06","ro_course_09_07","ro_course_09_08","ro_course_09_09","ro_course_09_10"]},
	{"title":"Справжні знавці","description":"Префікси, довгі слова та діакритика","words":["ro_course_10_01","ro_course_10_02","ro_course_10_03","ro_course_10_04","ro_course_10_05","ro_course_10_06","ro_course_10_07","ro_course_10_08","ro_course_10_09","ro_course_10_10"]},
]


static func entry(id: String) -> Dictionary:
	for item in ENTRIES:
		if item.id == id:
			return item
	return {}


static func time_limit(module: int) -> float:
	return lerpf(FIRST_WORD_SECONDS, LAST_WORD_SECONDS, clampf(module / 9.0, 0.0, 1.0))


static func max_points(module: int) -> float:
	return lerpf(FIRST_WORD_POINTS, LAST_WORD_POINTS, clampf(module / 9.0, 0.0, 1.0))


static func test_multiplier(correct: int) -> float:
	return 0.5 + correct * 0.1 if correct <= 5 else 1.0 + (correct - 5) * 0.2
