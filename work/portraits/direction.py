"""Practical lighting and composition notes by catalogue slot. No external image sources."""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def names(file, field):
    txt = (ROOT / "godot/sim" / file).read_text(encoding="utf8")
    values = re.search("const " + field + r":=(\[.*?\]\])", txt, re.S)
    return json.loads(values[1])


LAND = names("eras.gd", "NAMES")
AIR = names("air_catalog.gd", "JET_NAMES")
NAMES = [[e[era] for e in LAND] + AIR[era] for era in range(3)]
HUMAN = (0, 6, 7)
SKY = (18, 21, 22, 23)
SUBJECTS = [
    "adult Soviet rifleman in an olive steel helmet carrying a Kalashnikov rifle with a wooden stock, intent gaze to the right",
    "tracked infantry fighting vehicle with a wedge front, six road wheels, small round turret and a slim cannon pointing right",
    "main battle tank, compact rounded cast turret with reactive armor tiles, six road wheels, track skirts, one long straight cannon pointing right",
    "light 4x4 amphibious scout car, two big black offroad wheels on this side, sloped front with armored windshields, small conical machine gun turret",
    "large tracked self propelled howitzer with high angular boxy turret, long thick cannon rising to the right, large muzzle brake",
    "heavy three axle 6x6 military cargo truck, tall rectangular grille, round headlights and khaki canvas canopy with tiedowns over the cargo",
    "adult veteran Soviet machine gunner with a mustache in a camouflage helmet with leafy scrim, aiming an RPK light machine gun with bipod",
    "adult Soviet soldier in olive steel helmet looking into the sight of a tripod mounted army anti-tank missile launcher, long round green launch tube",
    "eight wheeled armored personnel carrier, low boat shaped bow, four huge off road tires on this side, with a small gun turret",
    "low, streamlined tracked amphibious infantry fighting vehicle, compact turret with a long cannon and coaxial gun, six road wheels",
    "older medium tank with five large road wheels, exposed tracks, smooth low domed turret and a long straight gun",
    "main battle tank with broad skirts, compact thick turret, rooftop machine gun, long smooth gun extending towards the right, six road wheels",
    "small tracked armored reconnaissance vehicle, low silhouette with two thin tall whip antennas, upright raised radar sensor behind a short turret",
    "amphibious light tank, flat boat-shaped hull with small round mushroom turret, thin elevated cannon with muzzle brake",
    "tracked self propelled howitzer, low flat hull, round turret at the rear, large raised artillery barrel with perforated muzzle brake",
    "heavy self propelled artillery, enormous sloping exposed long cannon from rear, no turret, tracked chassis, low angular front cabin",
    "compact unarmed tracked utility tractor and armored carrier, angular tapered nose, low long flat roof with a small round hatch, exposed wheels",
    "vintage military 6x6 radio truck, big rigid boxy army workshop shelter with inset windows on the back, vented bonnet, separate curved cab, three chunky tires on this side",
    "Mi-24 attack helicopter flying low in profile to the right with a tandem bubble canopy, long tail boom and spinning main rotor, two stub wings with rocket pods",
    "Shilka tracked anti-aircraft vehicle with round radar dish folded up behind the turret and four slender parallel autocannon barrels pointing up at the right",
    "mobile surface to air missile system on an amphibious six-wheel chassis, raised round radar dish, rectangular closed launcher pods and angular cabin",
    "fighter jet with tapered swept wings, dark radome and single glass cockpit, banked in flight against the sky",
    "big interceptor jet with twin tall vertical fins, angular swept wings, two rectangular intakes and a long pointed black nose cone, in flight",
    "low-flying ground attack jet with broad wings, weathered green brown camouflage, a single tail fin and underwing rocket pods",
]
PLACES = [
    "a blurred line of birch trees and pale sky",
    "a dry forest track with pine trees behind",
    "a plain with drifting dust and a distant tree line",
    "a narrow gravel track through tall grass",
    "a meadow at dawn, hazy hills",
    "a dusty country road with pines in the distance",
    "a blurred woodland clearing",
    "a softly blurred golden meadow",
    "a sunlit valley road with dry grass at the roadside",
    "a shallow river crossing with water spray",
    "a dry field with grass and a distant hill",
    "a gravel road near a dark forest",
    "light mist over a wooded valley",
    "the muddy bank of a river with water splashing",
    "an open field with distant smoke against a pale sky",
    "dry grassland with faint dust and gun smoke",
    "rough grassy slopes, distant mountains",
    "a gravel road beside tall poplars",
    "a soft forested hillside below and blue sky behind",
    "an open grassy valley and hazy wooded slopes",
    "an open field near distant woods",
    "a deep blue sky above sunlit white cumulus clouds",
    "a pale high altitude blue sky and wispy white clouds",
    "soft hills far below, bright sky behind",
]
SHADES = [
    "olive drab paint, early autumn, dry golden grass and a hazy warm sky",
    "army green finish, summer, directional sunlight with cool shadows",
    "two-tone green and brown camouflage paint, cool light, distant snowy ridges",
]


def subject(e, i):
    overrides = {
        (
            0,
            1,
        ): "BMP-1 tracked armored infantry carrier, pointed glacis, very small conical turret with a short cannon",
        (
            2,
            1,
        ): "tracked infantry fighting vehicle with long thin autocannon, spaced side armour and applique plates, angular front",
        (
            0,
            2,
        ): "main battle tank on six wheels with a smooth rounded cast turret, long straight barrel pointing right, rubber side skirts",
        (
            2,
            2,
        ): "main battle tank with dark angular face, compact turret, wedge shaped explosive armor tiles, long straight cannon, rooftop machine gun",
        (
            0,
            9,
        ): "amphibious tracked infantry fighting vehicle, stocky turret, short cannon with a single small missile on top, sloped bow",
        (
            2,
            10,
        ): "older tank with five large wheels and small rectangular armour tiles surrounding a compact turret, long straight gun pointing to the right",
        (
            2,
            20,
        ): "Tor tracked surface to air missile vehicle, a large tall cuboid electronics tower with upright rectangular flat radar scanner on top, broad tracks",
        (
            0,
            21,
        ): "airborne single engine fighter jet in pale silver finish with swept back wings and single tall tail, slender dark grey nose cone",
        (
            0,
            23,
        ): "single engine fighter bomber with swept back wings, air intake in the nose, one tail fin and brown and green camouflage",
    }
    text = overrides.get((e, i), SUBJECTS[i])
    if i not in HUMAN:
        return "Soviet " + NAMES[e][i] + " " + text
    if e == 2:
        text = text.replace("steel helmet", "camouflaged helmet").replace(
            "a wooden stock", "a black polymer stock"
        )
    if e == 0:
        text = text.replace("olive steel", "matte khaki").replace(
            "camouflage helmet with leafy scrim", "field cap"
        )
    return text


def palette(e, i):
    if i in HUMAN:
        return [
            "warm khaki tunic, autumn colors",
            "olive drab fatigues, strong sunlight",
            "dark woodland camouflage uniform, cool daylight",
        ][e]
    if i == 18:
        return ["khaki green", "muted forest green and tan camo", "dark green and grey camo"][e]
    if i in (21, 22):
        return ["silver aluminum", "light blue grey paint", "blue grey camouflage pattern"][e]
    if i == 23:
        return ["ochre and green", "woodland olive and brown", "pale blue and moss green"][e] + " camouflage"
    return SHADES[e]


def describe(e, i):
    if i in HUMAN:
        setup = "Close portrait photo of one "
        material = "weathered face, leather chinstrap, individual hair and authentic uniform canvas texture"
    elif i in SKY:
        setup = "Professional air to air photograph of a single "
        material = "precise wing shape and a cockpit glint, panel lines, dark details and highlights on metal"
    else:
        setup = "Close low angle action photo of a single "
        material = (
            "real weathered metal, precise mechanical details, tires and dust"
            if i in (3, 5, 8, 17) or (i == 20 and e < 2)
            else "real weathered metal, fine detail, dusty steel tracks and road wheels"
        )
    basic = (
        setup
        + subject(e, i)
        + ". "
        + palette(e, i)
        + ". "
        + material
        + ". Background: "
        + PLACES[i]
        + ". Warm side lighting, deep blue shadows, cinematic contrast, vintage 35mm photograph, sharp detail."
    )
    edit = (
        "Recreate the reference as a sharply detailed, true to life documentary color photograph from the "
        + str(1970 + 10 * e)
        + "s. Retain the exact silhouette, scale and placement of this one "
        + subject(e, i)
        + ". "
        + "Render authentic "
        + material
        + ", "
        + palette(e, i)
        + ". Softly defocused background with "
        + PLACES[i]
        + ". Bright natural sunlight glances from the upper left. Cool deep shadows with warm rim lighting. Crisp focal detail, natural color, dramatic contrast. No text, numbers, badges, insignia, borders or logos."
    )
    return basic, edit
