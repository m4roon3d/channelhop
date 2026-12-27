"""Finer topics for a channel, like Food or Travel, from its iptv-org categories and its name.

topics(categories, name) -> ["Food", ...]   at most three, most specific first
genre_from_name(name)    -> a broad genre for a channel iptv-org only calls "general", or ""
Each topic belongs to one broad genre in GENRES (app.js), given in PARENT. A word in the
name counts only as a whole word, so "Cinema" is a film channel and "Cinemax" is not
matched by "cinema"."""
import re

# topic: (iptv-org categories, words in the name), in the order topics are listed
RULES = {
    "Food": ({"cooking"}, r"food|foods|cook|cooking|kitchen|recipes?|chef|cuisine|tasty|foodie|khana|rasoi|cocina|gourmet"),
    "Travel": ({"travel"}, r"travel|travels|tourism|voyage|explore|viaggi|viajes?|reisen?|wanderlust"),
    "Home and garden": (set(), r"garden|gardening|diy|homes|hgtv|makeover|interiors?"),
    "Health and fitness": (set(), r"health|fitness|yoga|wellness|ayush|ayurveda|workout"),
    "Fashion": (set(), r"fashion|fashiontv|beauty|runway|moda"),
    "Relax": ({"relax"}, r"relax|relaxing|ambient|fireplace|aquarium|calm|slow ?tv|chill"),
    "Comedy": ({"comedy"}, r"comedy|comedia|laugh|laughs|funny|humou?r|sitcoms?|stand-?up"),
    "Gaming": (set(), r"gaming|esports|e-sports|gamer"),
    "Films": ({"movies"}, r"movies?|cinema|cine|films?|filmy|kino|pelis|peliculas|películas"),
    "Series": ({"series"}, r"series|serie|novelas?|dramas?|serials?|telenovelas?"),
    "Classics": ({"classic"}, r"classics?|retro|vintage|nostalgia|throwback"),
    "Documentary": ({"documentary"}, r"docu|docs|documentary|documentaries|documental|dokus?"),
    "Science and tech": ({"science"}, r"science|sciences|tech|technology|space|ciencia|wissen"),
    "Nature": (set(), r"nature|wild|wildlife|animals?|natura|naturaleza|safari"),
    "History": (set(), r"history|historia|histoire|heritage"),
    "Weather": ({"weather"}, r"weather|meteo|météo|clima|wetter|tiempo"),
    "Football": (set(), r"football|soccer|futbol|fútbol|calcio|fussball|fußball|goal"),
    "Cricket": (set(), r"cricket"),
    "Motoring": ({"auto"}, r"motors?|motoring|auto|autos|cars?|racing|motorsports?|moto|gp"),
    "Outdoors": ({"outdoor"}, r"outdoors?|fishing|hunting|adventure|angling|pesca|caza"),
    "Cartoons": ({"animation"}, r"cartoons?|toons?|anime|animation|animados"),
    "Family": ({"family"}, r"family|familia|famille"),
}
PARENT = {
    "Food": "Lifestyle", "Travel": "Lifestyle", "Home and garden": "Lifestyle", "Health and fitness": "Lifestyle",
    "Fashion": "Lifestyle", "Relax": "Lifestyle", "Comedy": "Entertainment", "Gaming": "Entertainment",
    "Films": "Film and series", "Series": "Film and series", "Classics": "Film and series",
    "Documentary": "Learning", "Science and tech": "Learning", "Nature": "Learning", "History": "Learning",
    "Weather": "News", "Football": "Sport", "Cricket": "Sport", "Motoring": "Sport", "Outdoors": "Sport",
    "Cartoons": "Kids", "Family": "Kids",
}
# For channels iptv-org files under "general" only: a broad genre from the name
BROAD = [
    ("News", r"news|newsroom|samachar|khabar|khabre|noticias|noticiero|nachrichten|nieuws|novosti|haber|akhbar|24x7|tv ?9|journal"),
    ("Faith", r"church|gospel|bhakti|bhakthi|islam|islamic|quran|coran|catholic|christian|aastha|sanskar|devotional|god|jesus|cristo|católica|catolica|sat ?sang|sadhna|shalom|mercy|prayer|ministr(y|ies)|tabernacle|evangel\w*|iglesia|igreja|dharma|vedic|peace tv"),
    ("Music", r"music|musica|música|musik|muzik|muzika|hits|songs?|melody"),
    ("Kids", r"kids|kid|junior|jr|children|niños|ninos|enfants|kinder|baby|bal"),
    ("Sport", r"sports?|sport|deportes?|esportes?|sportv|arena"),
    ("Shopping", r"shop|shopping|teleshopping|tienda"),
    ("Parliament", r"parliament|parlamento|parlement|assembly|senado|senate|congress|lok sabha|rajya sabha|sansad|legislat\w*"),
    ("Business", r"business|biz|finance|financial|markets?|economy|economia|bolsa|money|profit"),
]


def _has(words, name):
    return re.search(rf"(?<!\w)(?:{words})(?!\w)", name, re.I) is not None


def topics(categories, name):
    cats = {c for c in categories if c}
    out = []
    for topic, (by_cat, words) in RULES.items():
        if cats & by_cat or _has(words, name):
            out.append(topic)
    # A film or series word in a kids', music or news channel's name says little
    if cats & {"kids", "music", "news"}:
        out = [t for t in out if t not in ("Films", "Series")]
    return out[:3]


def genre_from_name(name):
    for genre, words in BROAD:
        if _has(words, name):
            return genre
    return ""
