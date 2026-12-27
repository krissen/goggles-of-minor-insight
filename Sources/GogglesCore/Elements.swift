/// The words the game puts in front of an item's name when the item has been given an element.
/// They are not part of the item's name in the catalog, so a lookup may drop them. No other word may be
/// dropped: "Arisen" or "Battle" in front of a name makes it another item.
/// The words are those listed in Orna Fight Tracker's ItemMatcher.kt (github.com/Pokrzywnik/Orna-Fight-Tracker),
/// read on 2026-12-27; the grouping by element in the comments is ours and is not checked against the game.
public enum Elements {
    public static let words: Set<String> = [
        // fire
        "burning", "embered", "fiery", "flaming", "infernal", "scalding", "warm",
        // water
        "chilling", "icy", "oceanic", "snowy", "tidal", "winter",
        // earth
        "balanced", "earthly", "grounded", "natural", "organic", "rocky", "stony",
        // lightning
        "electric", "shocking", "sparking", "stormy", "thunderous",
        // holy
        "angelic", "bright", "divine", "moral", "pure", "purifying", "revered", "righteous", "saintly", "sublime",
        // dark
        "corrupted", "diabolic", "demonic", "gloomy", "impious", "profane", "unhallowed", "wicked",
        // dragon
        "beastly", "bestial", "chimeric", "dragonic", "wild",
        // no element
        "colorless", "customary", "normalized", "origin", "reformed", "renewed", "reworked",
    ]
}
