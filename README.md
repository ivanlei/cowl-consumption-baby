# cowl-consumption-baby

A KoLmafia relay page listing every food and booze in the game beside KoL's own
record of how many of each you have eaten or drunk in this character's life,
what each one is worth, how many you hold, and a button to buy or consume one.

## Why

KoL keeps that lifetime record and shows it at `showconsumption.php` — the page
behind your charsheet's **Favorite Food:** link. It is two long unsorted tables
of names and counts: no level, no fullness, no adventure yield, no quality,
nothing about whether you still have one, and nothing to do about it. KoLmafia
does not parse that page anywhere, so nothing surfaces it either.

This page is that record, joined to what KoLmafia knows about each item.

## Installing

In KoLmafia's graphical CLI:

```
git checkout https://github.com/ivanlei/cowl-consumption-baby
```

Then **Consumption Baby** appears in the relay browser's script menu — KoLmafia
names the entry after the file, turning its underscores into spaces. Nothing else
is needed: this installs into a vanilla KoLmafia and imports nothing from any
other script.

## The page

Two tabs, **Food** and **Booze**. One row per consumable, sorted by adventures
per point of organ, biggest first; every column sorts, and the row carries:

| column | what it is |
|---|---|
| picture | click it for a card with the stats and KoL's own description |
| item | a wiki link, in its quality's colour |
| Lvl | the level the item asks for |
| Full / Drunk | what it costs you |
| Adv | KoLmafia's recorded yield, a range averaged to its middle |
| **Adv/full**, **Adv/drunk** | the yield per point of organ |
| Quality | crappy through EPIC, and the four grades above it |
| Mall | KoLmafia's *last recorded* mall price, not a fresh one |
| Have | inventory, closet and display case together |
| Had | how many you have ever consumed, or **never** |

**Find** narrows both tabs to the names carrying what you type, and says how
many do. It is one CSS rule rather than a class written onto every row, so a
keystroke against nearly two thousand rows is a single style change.

**Filters** hides whole qualities — a tick hides — and has two more that are
the point of having the record at all: only the ones you hold, and only the
ones you have never had.

### Buying and eating

**Eat** / **Drink** consumes one, and says why not when it will not: wrong
organ, level too low, no room (it names the room left), nothing in inventory,
closet or display case, or the item's daily limit already spent. One taken out
of the closet or display case is taken out and said so.

**Buy** appears only on a row you hold none of, and does nothing at all until
you put a number in **Buy at most … meat** at the top of the page. It looks the
price up live, and refuses above your cap or above your meat, naming both. So
no press of it can spend meat you have not put a figure against.

### Hagnk's

**Have** is inventory + closet + display case, and deliberately not storage: in
a run, what is in Hagnk's is not something you can eat. The card you get from
the picture shows storage separately, so a pile there never silently reads as
none.

## Checking it

```
python3 .github/check.py
```

That is what CI runs: it resolves every ASH import, catches a call to a
function that is not defined or not imported, catches a reserved word used as a
name, parses `relay/ccb.js`, runs `tests/ccb.test.js`, holds the nine quality
keys to agreeing across the three files that name them, and refuses a fixture
carrying anything shaped like a session hash. None of that needs KoLmafia.

What it cannot do is compile ASH. For that, and for the parse itself, in
KoLmafia's CLI:

```
call scripts/ccb_data.test.ash
```

`tools/dev-install.sh` copies the page into your KoLmafia folder and puts
`testdata/showconsumption.html` in `data/` as `ccb_fixture.html`, which is what
that test reads. That fixture is a **made-up record in the real page's shape**,
not a saved one — no account's history is in this repository. The 36 checks pin
the parse against it: both halves, the row counts, counts with thousands
commas, a name with an apostrophe, a descid KoL has retired, a cafe
pseudoitem, a count cell carrying an attribute, the favourite marker on the top
row, the `whichfood` options not being read as rows, and that no food lands in
the booze half.

Measured against KoLmafia r29510 on 2026-12-03: **983 foods and 764 boozes**,
read off `$items[]` rather than out of `fullness.txt` and `inebriety.txt`,
which between them hold cafe pseudoitems and bracketed placeholders that are
not items at all.

## Files

```
relay/relay_Consumption_Baby.ash  the page -- and, through its name, the
                                  entry in KoLmafia's Scripts menu
relay/ccb_data.ash                the catalogue and the showconsumption parse
relay/ccb_do.ash                  the only script here that eats, drinks, buys
relay/ccb.css  relay/ccb.js       styling, tabs, filters, sorting, the card
relay/ccb_elvis.svg               the drawing in the heading, from Openclipart
testdata/showconsumption.html     a made-up record in the real page's shape
tests/                            the checks
tools/dev-install.sh              into a running KoLmafia
```

## Licence

[0BSD](LICENSE). Use it for anything, with or without attribution.

That covers the files here that are ours, and these are the ones that are not:

- The drawing in the heading, `relay/ccb_elvis.svg`, is
  [Elvis face](https://openclipart.org/detail/164305/elvis-face) by *luchapress*,
  uploaded to Openclipart in 2011. Everything on Openclipart is released under
  [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), so no credit is
  owed for it — it is named here because knowing where a file came from is worth
  more than the licence requires. The file is byte for byte as published; its
  colour is changed in the stylesheet, not in it.
- The item names and descids in `testdata/showconsumption.html`, and the item,
  effect and zone names throughout, are Asymmetric Publications'. That fixture
  is hand-written in the shape of a real `showconsumption.php` rather than a
  captured one, so no account's record is in here.
- The page shows KoL's own item pictures and item descriptions by fetching them
  through the player's own session as it draws. None of that is redistributed
  here; this repository holds no game art.
- The quality colours and the spectrum above EPIC were copied value for value
  from the theme our other relay pages share, which took the quality colours in
  turn from InventoryWTF's `wtf.css`.
