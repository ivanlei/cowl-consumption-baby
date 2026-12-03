// Checks the consumption parse and the per-item sums against testdata/showconsumption.html, a
// made-up record in the real page's shape -- nobody's actual one. tools/dev-install.sh puts it
// in KoLmafia's data folder as ccb_fixture.html.

import "relay/ccb_data.ash";

int ccb_failures = 0;

void check(boolean ok, string what) {
	if (ok) {
		print("  ok   " + what);
	} else {
		print("  FAIL " + what, "red");
		ccb_failures = ccb_failures + 1;
	}
}

int total(int [item] counts) {
	int sum = 0;
	foreach it, n in counts {
		sum = sum + n;
	}
	return sum;
}

void main() {
	string page = file_to_buffer("ccb_fixture.html").to_string();
	check(page.length() > 1000, "the fixture loaded");

	int [item] food;
	int [item] booze;
	ccbParseConsumption(page, food, booze);

	// Both halves have to come out, which is the thing most likely to break: the two tables are
	// the same shape and only the named booze anchor between them says where one ends. The
	// fixture writes seven food rows and four booze ones; of the food, one names a descid that
	// is not an item any more and one is a cafe pseudoitem, and of the booze, one is retired.
	check(count(food) == 5, "5 foods in the record, got " + count(food));
	check(count(booze) == 3, "3 boozes in the record, got " + count(booze));
	check(total(food) == 14003, "14,003 food eaten, got " + total(food));
	check(total(booze) == 1902, "1,902 booze drunk, got " + total(booze));

	// The top row of each table carries a bold YOUR FAVORITE! marker inside the row. If that got
	// swept into the match the name would not resolve and the count would be lost.
	check(food[$item[Hell ramen]] == 1234, "the favourite food's 1,234 came through");
	check(booze[$item[gimlet]] == 239, "the favourite booze's 239 came through");

	// Thousands commas, at four digits and at five.
	check(food[$item[fortune cookie]] == 12345, "12,345 parses as 12345");
	check(booze[$item[Ram's Face Lager]] == 1500, "1,500 parses as 1500");

	// A name with an apostrophe in it, resolved by descid rather than by text.
	check(food[$item[bowl of oriole's nest soup]] == 1, "bowl of oriole's nest soup: 1");

	// KoL writes some rows' count cell as `<td valign=top>`. The parse must not turn on that.
	check(food[$item[white chocolate chip cookies]] == 3,
		"a count cell carrying an attribute is still read");

	// A cafe pseudoitem names its descid as a quoted string rather than a number, so it cannot
	// match and gets no row -- which is right, since it is not an item and could not be bought
	// or eaten from one. The fixture carries one; this is the same shape on its own, so the
	// check says what it means rather than leaning on a total.
	int [item] cafeFood;
	int [item] cafeBooze;
	ccbParseConsumption("<a class=nounder href='javascript:descitem(\"-103_food\");'>"
		+ "video games hot dog</a>&nbsp;&nbsp;&nbsp;</td><td valign=top>6</td>",
		cafeFood, cafeBooze);
	check(count(cafeFood) == 0 && count(cafeBooze) == 0, "a cafe pseudoitem gets no row");

	// A plain row either side of the ones with markers on them.
	check(food[$item[herb brownies]] == 420, "herb brownies: 420");
	check(booze[$item[perpendicular hula]] == 163, "perpendicular hula: 163");

	// Nothing food-only leaks into the booze half or the other way about. The whichfood and
	// whichbooze selects name the same foods again further down each half, and are not rows.
	check(!(booze contains $item[herb brownies]), "herb brownies is not in the booze half");
	check(!(food contains $item[gimlet]), "gimlet is not in the food half");
	check(count(food) + count(booze) == 8, "the select options are not read as rows");

	// A page with no record at all -- a new character -- is empty rather than an error.
	int [item] noFood;
	int [item] noBooze;
	ccbParseConsumption("<html>nothing here</html>", noFood, noBooze);
	check(count(noFood) == 0 && count(noBooze) == 0, "a page with no record gives nothing");

	// --- what a row is worth ---------------------------------------------------------------
	// The yield is text, and all three shapes of it appear in KoLmafia's tables.
	check(ccbAvgOf("") == 0.0, "an unrecorded yield reads as 0");
	check(ccbAvgOf("5") == 5.0, "a fixed yield reads as itself");
	check(ccbAvgOf("30-40") == 35.0, "a range reads as its middle");
	check(ccbAvgOf("1-2") == 1.5, "a range averages to a fraction");
	check(ccbAvgAdv($item[Hell ramen]) > 0.0, "Hell ramen has a yield");

	// Adventures per point of organ, and the one that would divide by zero: a food asked about
	// as though it were booze.
	check(ccbAdvPerSize($item[Hell ramen], false) > 0.0, "Hell ramen has adv per fullness");
	check(ccbAdvPerSize($item[Hell ramen], true) == 0.0, "a food's adv per drunkenness is 0");
	check(ccbAdvPerSize($item[gimlet], false) == 0.0, "a booze's adv per fullness is 0");

	check(ccbSize($item[Hell ramen], false) == $item[Hell ramen].fullness, "fullness is the size");
	check(ccbSize($item[gimlet], true) == $item[gimlet].inebriety, "inebriety is the size");

	// --- the quality keys ------------------------------------------------------------------
	// Every key the filters offer has to be one ccbQualityKey can produce, or a tick would hide
	// nothing. The four grades above EPIC share the "above" key.
	boolean [string] keys;
	foreach k in $strings[crappy, decent, good, awesome, epic, above, drippy, quest, unknown] {
		keys[k] = true;
	}
	int unknowns = 0;
	foreach i, it in ccbCatalogue(false) {
		if (!(keys contains ccbQualityKey(it))) unknowns = unknowns + 1;
	}
	check(unknowns == 0, "every food's quality has a tick that would hide it, missing "
		+ unknowns);
	check(ccbQualityKey($item[seal-clubbing club]) == "unknown",
		"something with no quality is unknown");

	// --- the catalogue ---------------------------------------------------------------------
	item [int] foods = ccbCatalogue(false);
	item [int] boozes = ccbCatalogue(true);
	// 983 and 764 measured against KoLmafia r29510 on 2026-12-03. A lower bound rather than an
	// equality because KoL adds consumables and mafia's items.txt follows, so an equality here
	// would fail on an ordinary data update; below the figure means the organ read or the pass
	// over $items[] has broken, which is what this is for.
	check(count(foods) >= 983, "the food catalogue is the size of the game's, got " + count(foods));
	check(count(boozes) >= 764, "the booze catalogue likewise, got " + count(boozes));

	boolean sawRamen = false;
	boolean sawClub = false;
	foreach i, it in foods {
		if (it == $item[Hell ramen]) sawRamen = true;
		if (it == $item[seal-clubbing club]) sawClub = true;
	}
	check(sawRamen, "the food catalogue has Hell ramen in it");
	check(!sawClub, "the food catalogue has no club in it");

	// --- text ------------------------------------------------------------------------------
	check(ccbPlain("Newbiesport&trade; tent").contains_text("tent"), "an entity decodes");
	check(ccbPlain("&amp;apos;") == "'", "a doubly escaped apostrophe decodes");
	check(ccbAttr("bowl of oriole's nest soup").contains_text("&#39;"),
		"an apostrophe is escaped for an attribute");
	check(ccbQuoted("he said \"no\"") == "\"he said \\\"no\\\"\"", "a quote is escaped for JSON");

	print("");
	if (ccb_failures == 0) {
		print("All checks passed.", "green");
	} else {
		print(ccb_failures + " check(s) failed.", "red");
	}
}
