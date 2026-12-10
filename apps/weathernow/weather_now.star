"""
Applet: Weather Now
Summary: Current and feels-like temperatures
Description: Current and feels-like temperatures on a static weather screen.
Authors: JeffLac, RichardD012, gabe565 (Recreation of Tidbyt Original)

"""

load("encoding/json.star", "json")
load("http.star", "http")
load("i18n.star", "tr")
load("images/clear_full.png", CLEAR_FULL_IMAGE = "file")
load("images/clear_full@2x.png", CLEAR_FULL_IMAGE_2X = "file")
load("images/clouds_full.png", CLOUDS_FULL_IMAGE = "file")
load("images/clouds_full@2x.png", CLOUDS_FULL_IMAGE_2X = "file")
load("images/drizzle_full.png", DRIZZLE_FULL_IMAGE = "file")
load("images/drizzle_full@2x.png", DRIZZLE_FULL_IMAGE_2X = "file")
load("images/mist_full.png", MIST_FULL_IMAGE = "file")
load("images/mist_full@2x.png", MIST_FULL_IMAGE_2X = "file")
load("images/moon_full.png", MOON_FULL_IMAGE = "file")
load("images/moon_full@2x.png", MOON_FULL_IMAGE_2X = "file")
load("images/partly_moon_full.png", PARTLY_MOON_FULL_IMAGE = "file")
load("images/partly_moon_full@2x.png", PARTLY_MOON_FULL_IMAGE_2X = "file")
load("images/partly_sun_full.png", PARTLY_SUN_FULL_IMAGE = "file")
load("images/partly_sun_full@2x.png", PARTLY_SUN_FULL_IMAGE_2X = "file")
load("images/rain_full.png", RAIN_FULL_IMAGE = "file")
load("images/rain_full@2x.png", RAIN_FULL_IMAGE_2X = "file")
load("images/snow_full.png", SNOW_FULL_IMAGE = "file")
load("images/snow_full@2x.png", SNOW_FULL_IMAGE_2X = "file")
load("images/thunderstorm_full.png", THUNDERSTORM_FULL_IMAGE = "file")
load("images/thunderstorm_full@2x.png", THUNDERSTORM_FULL_IMAGE_2X = "file")
load("render.star", "canvas", "render")
load("schema.star", "schema")
load("sunrise.star", "sunrise")
load("time.star", "time")

DEFAULT_LOCATION = """
{
	"lat": "40.6781784",
	"lng": "-73.9441579",
	"description": "Brooklyn, NY, USA",
	"locality": "Brooklyn",
	"place_id": "ChIJCSF8lBZEwokRhngABHRcdoI",
	"timezone": "America/New_York"
}
"""

DEFAULT_CACHE_MINS = 5

WEATHER_FULL_IMAGE = {
    "Thunderstorm": THUNDERSTORM_FULL_IMAGE,
    "Clear": CLEAR_FULL_IMAGE,
    "Clouds": CLOUDS_FULL_IMAGE,
    "Snow": SNOW_FULL_IMAGE,
    "Partly_Sun": PARTLY_SUN_FULL_IMAGE,
    "Mist": MIST_FULL_IMAGE,
    "Drizzle": DRIZZLE_FULL_IMAGE,
    "Rain": RAIN_FULL_IMAGE,
    "Clear_Night": MOON_FULL_IMAGE,
    "Partly_Sun_Night": PARTLY_MOON_FULL_IMAGE,
}

WEATHER_FULL_IMAGE_2X = {
    "Thunderstorm": THUNDERSTORM_FULL_IMAGE_2X,
    "Clear": CLEAR_FULL_IMAGE_2X,
    "Clouds": CLOUDS_FULL_IMAGE_2X,
    "Snow": SNOW_FULL_IMAGE_2X,
    "Partly_Sun": PARTLY_SUN_FULL_IMAGE_2X,
    "Mist": MIST_FULL_IMAGE_2X,
    "Drizzle": DRIZZLE_FULL_IMAGE_2X,
    "Rain": RAIN_FULL_IMAGE_2X,
    "Clear_Night": MOON_FULL_IMAGE_2X,
    "Partly_Sun_Night": PARTLY_MOON_FULL_IMAGE_2X,
}

def current_weather(lat, lng, units, onecall_key, standard_key, ttl):
    base = "https://api.openweathermap.org/data/"
    query = "?lat={}&lon={}&units={}&appid=".format(lat, lng, units)
    if onecall_key:
        rep = http.get(base + "4.0/onecall/current" + query + onecall_key, ttl_seconds = ttl)
        if rep.status_code == 200:
            data = json.decode(rep.body()).get("data", [])
            if data and data[0].get("temp") != None:
                return data[0]
        rep = http.get(base + "3.0/onecall" + query + onecall_key, ttl_seconds = ttl)
        if rep.status_code == 200:
            current = json.decode(rep.body()).get("current", {})
            if current.get("temp") != None:
                return current

    if standard_key:
        rep = http.get(base + "2.5/weather" + query + standard_key, ttl_seconds = ttl)
        if rep.status_code == 200:
            data = json.decode(rep.body())
            current = data.get("main", {})
            current["weather"] = data.get("weather", [])
            if current.get("temp") != None:
                return current
    return None

def main(config):
    scale = 2 if canvas.is2x() else 1
    loc = json.decode(config.get("location", DEFAULT_LOCATION))
    lat, lng = loc["lat"], loc["lng"]
    timezone = loc.get("timezone") or time.tz()
    onecall_key = config.str("api_v3", "").strip()
    standard_key = config.str("api_v2", "").strip()
    if not onecall_key and not standard_key:
        return error_display("Add API key", scale)
    cache = config.str("cache_mins", "5").strip()
    ttl = max(1, int(cache)) * 60 if cache.isdigit() else 300
    current = current_weather(lat, lng, config.get("units", "imperial"), onecall_key, standard_key, ttl)
    if current == None:
        return error_display("Weather API error", scale)

    conditions = current.get("weather", [])
    condition = map_weather_main(conditions[0]) if conditions else ""
    now = time.now()
    if sunrise.elevation(float(lat), float(lng), now) < 0:
        condition = night_variant(condition)
    image_scale = 1 if config.bool("force_1x_images") else scale
    background = get_weather_image(condition, image_scale)
    layers = [render.Box(width = 64 * scale, height = 32 * scale, color = "#000")]
    if background:
        layers.append(render.Image(src = background, width = 64 * scale, height = 32 * scale))

    day_top = get_should_render_day_at_top(condition)
    layers.append(render.Padding(
        pad = (2 * scale, (1 if day_top else 22) * scale, 0, 0),
        child = render.Text(_get_day_abbr(now.in_location(timezone)), font = "5x8" if scale == 1 else "terminus-16", color = "#FFF"),
    ))
    font = "tb-8" if scale == 1 else "terminus-16"
    layers.append(render.Row(
        expanded = True,
        main_align = "end",
        cross_align = "start",
        children = [render.Padding(
            pad = (0, 14 * scale, 2 * scale, 0),
            child = render.Column(
                cross_align = "end",
                children = [
                    render.Text(format_temp(current["temp"]), font = font, color = "#FFF"),
                    render.Text(format_temp(current.get("feels_like")), font = font, color = "#888"),
                ],
            ),
        )],
    ))
    return render.Root(child = render.Stack(children = layers))

def format_temp(value):
    if value == None:
        return "--"
    rounded = int(abs(value) + 0.5)
    return "%d°" % (-rounded if value < 0 else rounded)


def night_variant(forecast):
    # Only the sunny pictures have a night version
    if forecast in ("Clear", "Partly_Sun"):
        return forecast + "_Night"
    return forecast

def get_should_render_day_at_top(forecast):
    if forecast == "Snow":
        return True
    return False

def _get_day_abbr(date):
    abbr = date.format("Mon")[:3].upper()
    return tr(abbr)

def get_weather_image(forecast, scale = 1):
    image = None
    if scale == 2:
        image = WEATHER_FULL_IMAGE_2X.get(forecast)
    if not image:
        image = WEATHER_FULL_IMAGE.get(forecast)
    return image.readall() if image else ""

def map_weather_main(weather):
    """
    Map an OpenWeather "weather" entry to the app's image key.
    """
    weather_main = weather["main"]

    # Check if icon starts with 02 or 03 and override weather_main
    if weather["icon"].startswith(("02", "03")):
        weather_main = "Partly_Sun"

    # Check if weather is some atmospheric condition that can be represented as fog
    if weather_main == "Haze" or weather_main == "Smoke" or weather_main == "Ash":
        weather_main = "Mist"

    return weather_main

def error_display(message, scale = 1):
    return render.Root(
        child = render.Text(message, font = "tb-8" if scale == 1 else "terminus-12"),
    )

def get_schema():
    options = [
        schema.Option(
            display = "Fahrenheit",
            value = "imperial",
        ),
        schema.Option(
            display = "Celsius",
            value = "metric",
        ),
    ]

    return schema.Schema(
        version = "1",
        fields = [
            schema.Location(
                id = "location",
                name = "Location",
                desc = "Location for the display of the weather.",
                icon = "locationDot",
            ),
            schema.Dropdown(
                id = "units",
                name = "Units",
                desc = "Display units.",
                default = options[0].value,
                options = options,
                icon = "calendar",
            ),
            schema.Text(
                id = "api_v3",
                name = "OpenWeather One Call API Key (Optional)",
                desc = "One Call API 4.0 (or 3.0) key for enhanced features. Requires 'One Call by Call' subscription with 1000 free calls/day.",
                icon = "gear",
                secret = True,
            ),
            schema.Text(
                id = "api_v2",
                name = "OpenWeather API 2.5 Key",
                desc = "Enter your Standard API 2.5 key to show current and feels-like temperatures. The One Call key above is optional.",
                icon = "gear",
                secret = True,
            ),
            schema.Text(
                id = "cache_mins",
                name = "Cache Duration",
                desc = "How long to cache weather data (in minutes)",
                icon = "clock",
                default = str(DEFAULT_CACHE_MINS),
            ),
            schema.Toggle(
                id = "force_1x_images",
                name = "Force 1x Images",
                desc = "The two-day forecast images have been upscaled to 2x. Enable this if you prefer the crispier look of the 1x images.",
                icon = "magnifyingGlass",
                default = False,
            ) if canvas.is2x() else None,
        ],
    )
