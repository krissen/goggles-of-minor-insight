/// The text typed to calibrate the keyboard: one for each language of its letters, using all of them.
public enum CalibrationText {
    public static func text(for language: String) -> String { texts[language] ?? texts["en"]! }

    private static let texts = [
        "en": "the quick brown fox jumps over the lazy dog pack my box with five dozen liquor jugs how vexingly quick daft zebras jump sphinx of black quartz judge my vow the five boxing wizards jump quickly",
        "sv": "yxskaftbud ge vår wczonmö iqhjälp flygande bäckasiner söka hwila på mjuka tuvor vår gäst quizade om exakta zoner i öster där björkar växer på höjden och älgen går lugnt förbi sjön",
        "fi": "wieniläinen siouxia puhuva ökyzombi diggaa åsan roquefort tacoja törkylempijävongahdus on vanha pangrammi viekas kettu juoksi pellon yli ja söi mansikoita metsän reunalla hyvällä säällä",
        "nb": "vår sære zulu fra badeøya spilte jo whist og quickstep i min taxi jeg går på tur i skogen med hunden og ser på blåbær og rødkål før været skifter og kvelden kommer",
        "da": "høj bly gom vandt fræk sexquiz på wc den gamle færge sejler over sundet mens børnene spiser rødgrød med fløde på dækket og kaptajnen synger en sang om zebraer",
        "de": "zwölf boxkämpfer jagen viktor quer über den sylter deich franz jagt im verwahrlosten taxi quer durch bayern vogel quax zwickt johnys pferd über die grünen hügel",
    ]
}
