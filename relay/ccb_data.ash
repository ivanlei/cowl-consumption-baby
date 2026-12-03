// ccb_data.ash -- what the Consumption page knows: the catalogue of every food and booze in the
// game, and KoL's own lifetime record of the ones this character has had.
//
// The record is the reason this page exists. KoL keeps a per-item count of everything you have
// ever eaten or drunk and shows it at showconsumption.php -- the page your charsheet's "Favorite
// Food:" link goes to -- and KoLmafia does not parse that page anywhere. So nothing here can be
// read out of a preference or a KoLmafia table; it is fetched and parsed.
//
// Nothing in this file acts. The page draws from it (relay_Consumption_Baby.ash) and only ccb_do.ash
// eats, drinks or buys.

// The KoLmafia project this installs as: what `git checkout` named the folder it cloned into.
string CCB_GIT_PROJECT = "ivanlei-cowl-consumption-baby";

// --- the page's own files ---------------------------------------------------------------------

// A version for one of our files, so a browser fetches it again after an update.
//
// A browser can hold a .js or .css from KoLmafia's relay server across an update and go on running
// the old one, so each address carries a version and a new version is a new address. The commit
// changes with every `git update`; the file's length catches a copy put in place by hand, which is
// what tools/dev-install.sh does.
string ccbAssetVersion(string file) {
	string commit = git_info(CCB_GIT_PROJECT).commit;
	string at = commit.length() > 12 ? commit.substring(0, 12) : commit;
	return (at == "" ? "n" : at + "-") + file_to_buffer(file).length();
}

string ccbAsset(string file) {
	return "/" + file + "?v=" + ccbAssetVersion(file);
}

string ccbStyleLink(string file) {
	return "<link rel='stylesheet' type='text/css' href='" + ccbAsset(file) + "'>";
}

string ccbScriptTag(string file) {
	return "<script type='text/javascript' src='" + ccbAsset(file) + "'></script>";
}

// --- text ------------------------------------------------------------------------------------

// A name as plain text. KoL writes HTML entities into names themselves (KoLmafia keeps
// `Newbiesport&trade; tent` exactly as it was given) and some sources escape twice, so decode
// until it stops changing, bounded. &apos; is an XML entity KoLmafia doesn't decode, so it is
// replaced by hand inside the loop, to catch an "&amp;apos;" on the way past.
string ccbPlain(string name) {
	string out = name.replace_string("&apos;", "'");
	for i from 1 upto 5 {
		string once = out.entity_decode().replace_string("&apos;", "'");
		if (once == out) return out;
		out = once;
	}
	return out;
}

// Safe inside a single-quoted HTML attribute. The names in here carry apostrophes
// ("bowl of oriole's nest soup"), trademark signs and the occasional quotation mark.
string ccbAttr(string s) {
	return s.replace_string("&", "&amp;")
		.replace_string("<", "&lt;")
		.replace_string(">", "&gt;")
		.replace_string("\"", "&quot;")
		.replace_string("'", "&#39;");
}

// A JSON string, for the answers ccb_do.ash writes.
string ccbQuoted(string s) {
	return "\"" + s.replace_string("\\", "\\\\").replace_string("\"", "\\\"")
		.replace_string("\n", " ").replace_string("\r", " ") + "\"";
}

// --- what an item is worth -------------------------------------------------------------------

// The middle of a recorded adventure yield. KoLmafia keeps the yield as text because it is
// usually a range: "" for nothing known, "5" for a fixed yield, "30-40" for a range. Taking a
// string rather than an item so the three shapes can be checked without an item that has each.
float ccbAvgOf(string adv) {
	if (adv == "") return 0.0;
	string [int] ends = adv.split_string("-");
	if (count(ends) == 2 && ends[0] != "" && ends[1] != "") {
		return (ends[0].to_float() + ends[1].to_float()) / 2.0;
	}
	return adv.to_float();
}

float ccbAvgAdv(item it) {
	return ccbAvgOf(it.adventures);
}

// How big the organ hit is, on whichever organ this row is about.
int ccbSize(item it, boolean booze) {
	return booze ? it.inebriety : it.fullness;
}

// Adventures per point of organ, which is the column worth sorting on. Zero when the organ is not
// the one this row is about, rather than a division by zero.
float ccbAdvPerSize(item it, boolean booze) {
	int size = ccbSize(it, booze);
	if (size <= 0) return 0.0;
	return ccbAvgAdv(it) / size.to_float();
}

// One key per quality, as a class and as a filter value.
//
// KoLmafia's fullness.txt and inebriety.txt between them use crappy, decent, good, awesome, EPIC,
// four grades above EPIC, drippy, quest and a couple with nothing at all. The four supers are one
// key, "above", the way our discovery filters already group them: they are rare enough that nine
// ticks would be a worse control than eight, and nobody hides "super ultra EPIC" without meaning
// the rest.
string ccbQualityKey(item it) {
	string q = it.quality;
	switch (q) {
	case "crappy":  return "crappy";
	case "decent":  return "decent";
	case "good":    return "good";
	case "awesome": return "awesome";
	case "EPIC":    return "epic";
	case "drippy":  return "drippy";
	case "quest":   return "quest";
	}
	if (q.contains_text("EPIC")) return "above";
	return "unknown";
}

// --- what you hold ---------------------------------------------------------------------------

// Inventory, closet and display case, and deliberately not Hagnk's.
//
// Those three are what you can act on now: a run can't reach storage, so counting it would offer
// an Eat button for something out of reach and hide a mall buy you actually need. Storage is shown
// on its own in the popover (ccbStored) so a pile in there is never silently invisible.
int ccbOwned(item it) {
	return it.item_amount() + it.closet_amount() + it.display_amount();
}

int ccbStored(item it) {
	return it.storage_amount();
}

// --- the lifetime record ---------------------------------------------------------------------

string ccbConsumptionPage() {
	return visit_url("showconsumption.php");
}

// descid -> item, over every item in the game.
//
// The consumption page names each row twice: as text, and as the descid in its descitem() link.
// The descid is the one to key on. Names on that page are HTML with entities in them, a name can
// change between KoL writing it and KoLmafia storing it, and two items have been known to share a
// name; a descid is the game's own identifier for exactly one item and needs no decoding.
item [string] ccbByDescid() {
	item [string] found;
	foreach it in $items[] {
		string did = it.descid;
		if (did != "") found[did] = it;
	}
	return found;
}

// Fill in the two lifetime counts from one fetch of the page.
//
// The page is two tables of the same shape -- food first, then an `<a name='booze'>` anchor and
// the booze -- each row a descitem() link, the name, and the count. The count carries thousands
// commas once it passes a thousand, which it does on an old account. A row whose descid is not an
// item any more (KoL has retired foods) is skipped rather than guessed at.
void ccbParseConsumption(string page, int [item] food, int [item] booze) {
	item [string] byDescid = ccbByDescid();
	int split = page.index_of("a name='booze'");
	if (split < 0) split = page.length();

	// The count cell is `<td[^>]*>` rather than a bare `<td>` because KoL writes some rows with
	// `<td valign=top>` -- 6 of 537 on a real page -- and a parse that turned on an incidental
	// attribute would drop a row for a reason nobody chose. What DOES the excluding is the
	// descid: a real item's is a bare number, and a cafe pseudoitem's is a quoted string
	// (`descitem("-103_food")`, the video games hot dog and its kin), which this cannot match.
	// That is deliberate -- a cafe item is not an item, has no row in the catalogue, and could
	// not be bought or eaten from one.
	string pattern = "descitem\\((\\d+)\\);'>([^<]+)</a>(?:&nbsp;)*</td><td[^>]*>([\\d,]+)</td>";
	for half from 0 upto 1 {
		string segment = half == 0
			? page.substring(0, split)
			: page.substring(split, page.length());
		matcher m = create_matcher(pattern, segment);
		while (find(m)) {
			string did = group(m, 1);
			if (!(byDescid contains did)) continue;
			item it = byDescid[did];
			// to_string() in the middle is load-bearing: replace_string answers a buffer, and
			// to_int() of a buffer is 0 with no error anywhere, so the whole record would read
			// as a page of items eaten zero times. Measured 2026-12-03 -- the same is true of
			// to_int(replace_string(...)) written as plain calls, so it is the buffer and not
			// the method chain.
			string count = group(m, 3).to_string().replace_string(",", "").to_string();
			int had = count.to_int();
			if (half == 0) food[it] = had; else booze[it] = had;
		}
	}
}

// --- the catalogue ---------------------------------------------------------------------------

// Every item that takes up the organ this tab is about.
//
// Read off the items themselves rather than out of fullness.txt and inebriety.txt, which between
// them hold rows that are not items at all -- cafe pseudoitems, and bracketed placeholders KoL
// uses for unreleased things -- and which would have to be mapped back to items anyway.
item [int] ccbCatalogue(boolean booze) {
	item [int] rows;
	int n = 0;
	foreach it in $items[] {
		if (ccbSize(it, booze) > 0) {
			rows[n] = it;
			n = n + 1;
		}
	}
	return rows;
}
