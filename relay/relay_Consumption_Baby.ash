// relay_Consumption_Baby.ash -- the Consumption Baby page: every food and booze in the game, what
// it is worth, how many you hold, and how many you have ever had.
//
// The file name is the name in KoLmafia's Scripts menu: KoLmafiaCLI strips the relay_ prefix and
// the extension and turns underscores into spaces (KoLmafiaCLI.java:1007), so renaming this file
// renames the menu entry, and nothing else states it.
//
// The last of those is the point. KoL keeps a lifetime count per item and shows it at
// showconsumption.php as two unsorted tables of bare names; ccb_data.ash parses that and this
// page puts it beside what KoLmafia knows -- level, organ size, adventure yield, quality, what is
// in your inventory, closet and display case -- so "have I ever had this, and is it any good"
// is one row rather than three lookups.
//
// Drawing only. ccb_do.ash is the one script here that eats, drinks or buys, and ccb.js is what
// calls it.
//
// WHY THE ROWS ARE DRAWN HERE AND FILTERED IN CSS. There are getting on for two thousand rows
// between the tabs, and this page is read on an iPad as often as a laptop. Every filter is a
// class on the table's container matched against an attribute on the row, so hiding a thousand
// rows is one class change and no per-row work; the JS only ever has to do real work to sort.

import <ccb_data.ash>

// One row. Everything the browser needs to filter, sort and act on it is an attribute, because
// the alternative is a second copy of the table in a script tag.
string ccbRow(item it, boolean booze, int had) {
	int size = ccbSize(it, booze);
	float adv = ccbAvgAdv(it);
	float per = ccbAdvPerSize(it, booze);
	int own = ccbOwned(it);
	int stored = ccbStored(it);
	int price = it.historical_price();
	string name = ccbPlain(it.name);
	string key = ccbQualityKey(it);

	buffer r;
	r.append("<tr class='ccb-row' data-q='" + key + "'");
	r.append(" data-id='" + it.to_int() + "'");
	r.append(" data-name='" + ccbAttr(name) + "'");
	r.append(" data-lvl='" + it.levelreq + "'");
	r.append(" data-size='" + size + "'");
	r.append(" data-adv='" + adv + "'");
	r.append(" data-per='" + per + "'");
	r.append(" data-own='" + own + "'");
	r.append(" data-stored='" + stored + "'");
	r.append(" data-had='" + had + "'");
	r.append(" data-price='" + price + "'");
	r.append(" data-img='" + ccbAttr(it.image) + "'");
	r.append(" data-descid='" + it.descid + "'");
	// Markers, so a "show only" filter is a `:not([attr])` rule rather than arithmetic in CSS.
	if (own > 0) r.append(" data-have='1'");
	if (had < 1) r.append(" data-never='1'");
	r.append(">");

	r.append("<td class='ccb-icon'><img src='/images/itemimages/" + ccbAttr(it.image)
		+ "' alt='" + ccbAttr(name) + "' width='30' height='30' class='ccb-img'></td>");
	r.append("<td class='ccb-name'><a class='ccb-wiki ccb-q-" + key
		+ "' target='_blank' rel='noreferrer'"
		+ " href='https://wiki.kingdomofloathing.com/index.php?go=Go&amp;search="
		+ name.url_encode() + "'>" + ccbAttr(name) + "</a></td>");
	r.append("<td class='ccb-num'>" + it.levelreq + "</td>");
	r.append("<td class='ccb-num'>" + size + "</td>");
	r.append("<td class='ccb-num'>" + (adv > 0 ? to_string(adv, "%.1f") : "&mdash;") + "</td>");
	r.append("<td class='ccb-num ccb-per'>" + (per > 0 ? to_string(per, "%.2f") : "&mdash;")
		+ "</td>");
	r.append("<td class='ccb-q ccb-q-" + key + "'>" + ccbAttr(it.quality == "" ? "?" : it.quality)
		+ "</td>");
	r.append("<td class='ccb-num'>" + (price > 0 ? to_string(price) : "&mdash;") + "</td>");
	r.append("<td class='ccb-num ccb-own'>" + own + "</td>");
	r.append("<td class='ccb-num ccb-had'>" + (had > 0 ? to_string(had) : "never") + "</td>");

	// Eat or drink is always offered; whether it can happen is ccb_do.ash's to answer, with a
	// reason. Buy only appears when you hold none, which is what you asked the page for.
	r.append("<td class='ccb-do'>");
	r.append("<button type='button' class='ccb-go ccb-eat'>" + (booze ? "Drink" : "Eat")
		+ "</button>");
	if (own < 1) r.append("<button type='button' class='ccb-go ccb-buy'>Buy</button>");
	r.append("<span class='ccb-rowsaid'></span></td>");
	r.append("</tr>\n");
	return r.to_string();
}

// A sortable column heading. `sorted` marks the one the rows already arrived in, which the page
// sorts server-side (see ccbPane) rather than leaving to a reflow at load.
string ccbHead(string key, string label, string title, boolean sorted) {
	return "<th class='ccb-th" + (sorted ? " ccb-sorted" : "") + "' data-sort='" + key
		+ "' tabindex='0' role='button'"
		+ (title == "" ? "" : " title='" + ccbAttr(title) + "'") + ">" + label + "</th>";
}

string ccbHead(string key, string label, string title) {
	return ccbHead(key, label, title, false);
}

void ccbPane(buffer out, boolean booze, int [item] consumed) {
	string organ = booze ? "inebriety" : "fullness";
	string pane = booze ? "booze" : "food";
	item [int] rows = ccbCatalogue(booze);

	// Sorted here rather than by ccb.js at load: a thousand rows reordered in the browser is a
	// visible reshuffle on a tablet, and sorting server-side also means the page is in the right
	// order before any script runs. Two passes because ASH's sort is Java's and so is stable:
	// sorting by name first leaves rows of equal yield in name order, which is the same tie-break
	// ccbRank.compare uses, so clicking this column does not quietly reorder the ties.
	sort rows by ccbPlain(value.name).to_lower_case();
	sort rows by -ccbAdvPerSize(value, booze);

	int had = 0;
	foreach i, it in rows {
		if ((consumed contains it) && consumed[it] > 0) had = had + 1;
	}

	out.append("<div id='ccb-pane-" + pane + "' class='ccb-pane' role='tabpanel'"
		+ (booze ? " hidden" : "") + ">\n");
	out.append("<p class='ccb-note'>" + count(rows) + " " + pane
		+ " items in the game. You have consumed <b>" + had + "</b> of them."
		+ " <span class='ccb-found' hidden></span></p>\n");
	out.append("<div class='ccb-wrap' id='ccb-wrap-" + pane + "'>\n");
	out.append("<table class='ccb-table'><thead><tr>");
	out.append("<th class='ccb-th-plain'></th>");
	out.append(ccbHead("name", "Item", "Sort by name"));
	out.append(ccbHead("lvl", "Lvl", "Level required to use it"));
	out.append(ccbHead("size", booze ? "Drunk" : "Full", "How much " + organ + " it costs"));
	out.append(ccbHead("adv", "Adv", "KoLmafia's recorded yield, averaged over its range"));
	out.append(ccbHead("per", "Adv/" + (booze ? "drunk" : "full"),
		"Adventures per point of " + organ, true));
	out.append(ccbHead("q", "Quality", "Sort by quality"));
	out.append(ccbHead("price", "Mall", "KoLmafia's last recorded mall price, not a fresh one"));
	out.append(ccbHead("own", "Have", "Inventory, closet and display case together"));
	out.append(ccbHead("had", "Consumed", "How many you have consumed, ever"));
	out.append("<th class='ccb-th-plain'></th>");
	out.append("</tr></thead>\n<tbody>\n");
	foreach i, it in rows {
		int n = (consumed contains it) ? consumed[it] : 0;
		out.append(ccbRow(it, booze, n));
	}
	out.append("</tbody></table>\n</div>\n</div>\n");
}

// The filters, as ticks that hide. Which way a group's ticks run is said by its heading, because
// a row of chips has nowhere to write it down.
void ccbFilters(buffer out) {
	out.append("<div id='ccb-filters-panel' class='ccb-panel' hidden>\n");
	out.append("<div class='ccb-group'><div class='ccb-group-head'>Show these qualities</div>\n");
	// Every quality KoLmafia's two tables actually use gets its own tick. The four grades above
	// EPIC share one, the way our discovery filters already group them: nobody picks "super ultra
	// EPIC" without meaning the rest.
	//
	// A tick SHOWS here, against the house default of a tick hiding, so every box starts ticked
	// and unticking one takes that quality off the page. ccb.js turns an unticked box into the
	// ccb-hide-<key> class the stylesheet already works in, so what changed is the control and
	// not the mechanism.
	string [int] keys;
	string [int] labels;
	keys[0] = "crappy";  labels[0] = "crappy";
	keys[1] = "decent";  labels[1] = "decent";
	keys[2] = "good";    labels[2] = "good";
	keys[3] = "awesome"; labels[3] = "awesome";
	keys[4] = "epic";    labels[4] = "EPIC";
	keys[5] = "above";   labels[5] = "above EPIC";
	keys[6] = "drippy";  labels[6] = "drippy";
	keys[7] = "quest";   labels[7] = "quest";
	keys[8] = "unknown"; labels[8] = "unknown";
	foreach i, k in keys {
		out.append("<label class='ccb-tick'><input type='checkbox' class='ccb-show' value='" + k
			+ "' checked><span class='ccb-q-" + k + "'>" + labels[i] + "</span></label>\n");
	}
	out.append("</div>\n");
	out.append("<div class='ccb-group'><div class='ccb-group-head'>Show only</div>\n");
	out.append("<label class='ccb-tick'><input type='checkbox' class='ccb-only' value='own'>"
		+ "<span>ones I own</span></label>\n");
	out.append("<label class='ccb-tick'><input type='checkbox' class='ccb-only' value='never'>"
		+ "<span>ones I never consumed</span></label>\n");
	out.append("</div>\n</div>\n");
}

// The drawing in the heading, written into the page rather than linked.
//
// KoLmafia's relay server answers a .svg with Content-Type: text/plain, and a browser will not
// draw an <img> whose type is not an image type -- SVG is not sniffed the way a JPEG is -- so a
// linked one is a broken picture. Written in, the content type never arises, there is one request
// fewer, and the lines can take the page's own ink through currentColor (see ccb.css), which is
// what makes it right in dark as well as light without a second copy or a filter.
//
// The file itself is Openclipart's, byte for byte, so that what is here is what was published
// there; the colour is changed in the stylesheet rather than in the file. The XML declaration in
// front of it is dropped, since it is not valid inside an HTML document. If the file is missing
// the heading simply has no picture, which is better than a page that will not render.
//
// It is decorative, hence aria-hidden: a reader speaking the page should say the heading and move
// on rather than describe a drawing.
string ccbDrawing() {
	string svg = file_to_buffer("ccb_elvis.svg").to_string();
	int at = svg.index_of("<svg");
	if (at < 0) return "";
	return "<span class='ccb-hero' aria-hidden='true'>" + svg.substring(at, svg.length())
		+ "</span>";
}

void main() {
	int [item] food;
	int [item] booze;
	ccbParseConsumption(ccbConsumptionPage(), food, booze);

	buffer out;
	out.append("<!DOCTYPE html>\n<html><head>\n");
	out.append("<title>Consumption Baby</title>\n");
	// The page's own text has an em dash and an arrow in it, and KoLmafia's relay server does not
	// put a charset on what it serves, so say it here or a browser guesses.
	out.append("<meta charset='utf-8'>\n");
	out.append("<meta name='viewport' content='width=device-width, initial-scale=1'>\n");
	out.append(ccbStyleLink("ccb.css") + "\n");
	out.append("<script type='text/javascript'>var ccbPwd = \"" + my_hash() + "\";</script>\n");
	out.append("</head>\n<body>\n<div id='ccb'>\n");

	out.append("<div class='ccb-head'>\n");
	out.append(ccbDrawing() + "\n");
	out.append("<div class='ccb-head-text'>\n");
	out.append("<h1>Consumption Baby</h1>\n");
	out.append("<p class='ccb-lede'>KoL's own lifetime record of everything you have eaten and"
		+ " drunk, beside what each one is worth. <b>Consumed</b> is that record;"
		+ " <b>Have</b> is your inventory, closet and display case.</p>\n");
	out.append("</div>\n</div>\n");

	out.append("<div class='ccb-tabs' id='ccb-tabs' role='tablist'>"
		+ "<button type='button' role='tab' class='ccb-tab ccb-on' data-tab='food'"
		+ " aria-selected='true'>Food</button>"
		+ "<button type='button' role='tab' class='ccb-tab' data-tab='booze'"
		+ " aria-selected='false'>Booze</button></div>\n");

	out.append("<div class='ccb-controls'>\n");
	// type=search rather than type=text, so a browser that offers a clear button in the field
	// offers it here; the page adds none of its own.
	out.append("<label class='ccb-find'>Find <input type='search' id='ccb-find' placeholder='name'"
		+ " autocomplete='off' spellcheck='false'></label>\n");
	out.append("<button type='button' class='ccb-btn' id='ccb-filters'>Filters"
		+ " <span class='ccb-badge' id='ccb-badge' hidden>0</span></button>\n");
	out.append("<label class='ccb-cap'>Buy at most <input type='number' id='ccb-cap' min='0'"
		+ " step='100' inputmode='numeric' placeholder='meat'> meat</label>\n");
	out.append("</div>\n");
	out.append("<div id='ccb-said' class='ccb-said'></div>\n");
	ccbFilters(out);

	ccbPane(out, false, food);
	ccbPane(out, true, booze);

	out.append("</div>\n");
	out.append(ccbScriptTag("ccb.js") + "\n");
	out.append("</body></html>\n");
	write(out.to_string());
}
