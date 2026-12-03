// tests/ccb.test.js -- the page's sorting, and that the nine quality keys agree across the three
// files that have to spell them the same.
//
// Run: node tests/ccb.test.js
//
// The filtering itself is CSS, so there is nothing here to call: a tick adds a class and a rule
// hides the rows. What can go wrong without anyone noticing is a key that only exists in two of
// the three places -- a tick with no rule hides nothing, and a quality ccb_data.ash can produce
// with no tick cannot be hidden at all -- so that is what this checks.

const assert = require('assert');
const fs = require('fs');
const path = require('path');

const rank = require('../relay/ccb.js');
const here = path.join(__dirname, '..');
const read = (f) => fs.readFileSync(path.join(here, f), 'utf8');

let failed = 0;
function check(ok, what) {
	console.log((ok ? 'ok   ' : 'FAIL ') + what);
	if (!ok) failed++;
}

// --- the quality order ---------------------------------------------------------------------
check(rank.QUALITY.length === 9, 'nine quality keys');
check(rank.QUALITY.indexOf('crappy') < rank.QUALITY.indexOf('decent')
	&& rank.QUALITY.indexOf('decent') < rank.QUALITY.indexOf('good')
	&& rank.QUALITY.indexOf('good') < rank.QUALITY.indexOf('awesome')
	&& rank.QUALITY.indexOf('awesome') < rank.QUALITY.indexOf('epic')
	&& rank.QUALITY.indexOf('epic') < rank.QUALITY.indexOf('above'),
	"they run in KoL's order, crappy to above EPIC");

// --- reading a row -------------------------------------------------------------------------
const row = (attrs) => ({ getAttribute: (n) => (n in attrs ? attrs[n] : null) });

check(rank.keyOf(row({ 'data-name': 'Hell Ramen' }), 'name') === 'hell ramen',
	'a name reads folded to lower case');
check(rank.keyOf(row({ 'data-q': 'epic' }), 'q') === 4, 'a quality reads as its place in the order');
check(rank.keyOf(row({ 'data-q': 'nonsense' }), 'q') === -1, 'an unknown quality reads as -1');
check(rank.keyOf(row({ 'data-per': '7.50' }), 'per') === 7.5, 'adv per organ reads as a number');
check(rank.keyOf(row({ 'data-adv': '' }), 'adv') === 0, 'an empty yield reads as 0, not NaN');
check(rank.keyOf(row({}), 'own') === 0, 'a missing attribute reads as 0, not NaN');
check(rank.keyOf(row({ 'data-name': '' }), 'name') === '', 'a missing name reads as empty');

// --- sorting -------------------------------------------------------------------------------
const rows = [
	row({ 'data-name': 'b food', 'data-per': '2', 'data-q': 'good' }),
	row({ 'data-name': 'a food', 'data-per': '9', 'data-q': 'crappy' }),
	row({ 'data-name': 'c food', 'data-per': '2', 'data-q': 'EPIC' }),
];
const names = (list) => list.map((r) => r.getAttribute('data-name'));

let sorted = rows.slice().sort((a, b) => rank.compare(a, b, 'per', false));
check(JSON.stringify(names(sorted)) === JSON.stringify(['a food', 'b food', 'c food']),
	'biggest adv per organ first, and the tie breaks by name');

sorted = rows.slice().sort((a, b) => rank.compare(a, b, 'per', true));
check(JSON.stringify(names(sorted)) === JSON.stringify(['b food', 'c food', 'a food']),
	'and the other way about, ties still by name');

sorted = rows.slice().sort((a, b) => rank.compare(a, b, 'name', true));
check(JSON.stringify(names(sorted)) === JSON.stringify(['a food', 'b food', 'c food']),
	'by name, A to Z');

// --- the three spellings of a quality ------------------------------------------------------
const css = read('relay/ccb.css');
const page = read('relay/relay_Consumption_Baby.ash');
const data = read('relay/ccb_data.ash');

// Capture groups, gathered one match at a time. A match-then-replace leaves whatever followed
// the closing quote stuck to the key, which is how an earlier version of this test compared two
// empty lists and called it a pass.
const all = (text, pattern) => {
	const out = [];
	const re = new RegExp(pattern.source, 'g');
	let m;
	while ((m = re.exec(text)) !== null) out.push(m[1]);
	return out;
};

const cssHides = all(css, /\.ccb-hide-([a-z]+)/);
const cssColours = all(css, /\.ccb-q-([a-z]+)/);
const ticks = all(page, /keys\[\d+\] = "([a-z]+)"/);
const produced = all(data, /return "([a-z]+)";/).filter((k) => rank.QUALITY.indexOf(k) >= 0);

// Both lists have to have something in them: comparing two empty lists always "passes".
const missing = (want, have, what) => {
	const gone = want.filter((k) => have.indexOf(k) < 0);
	check(want.length > 0 && have.length > 0 && gone.length === 0,
		what + (gone.length ? ': ' + gone.join(', ') : ''));
};

check(ticks.length === 9, 'the page offers nine ticks, got ' + ticks.length);
missing(rank.QUALITY, ticks, 'every key has a tick on the page');
missing(rank.QUALITY, cssHides, 'every key has a rule that hides it');
missing(rank.QUALITY, cssColours, 'every key has a colour rule');
missing(produced, rank.QUALITY, "every key ccb_data.ash returns is one the page knows");
check(produced.indexOf('unknown') >= 0 && produced.indexOf('above') >= 0,
	'the fallbacks, unknown and above EPIC, are among them');

// --- find by name --------------------------------------------------------------------------
// The selector is built by hand from whatever is typed, so a name holding a quote or a backslash
// would otherwise close the string early and throw on every keystroke.
check(rank.nameMatch('ramen') === '.ccb-row[data-name*="ramen" i]', 'a plain term');
check(rank.nameMatch('he"llo') === '.ccb-row[data-name*="he\\"llo" i]', 'a quote is escaped');
check(rank.nameMatch('a\\b') === '.ccb-row[data-name*="a\\\\b" i]', 'a backslash is doubled');
check(rank.nameMatch("oriole's") === '.ccb-row[data-name*="oriole\'s" i]',
	'an apostrophe needs nothing, inside double quotes');
check(/" i\]$/.test(rank.nameMatch('x')), 'the i flag is there, which is what makes it caseless');

// The attribute it looks in has to be the one the row actually carries.
check(page.indexOf("data-name='") > 0, 'the page writes data-name on every row');
check(rank.nameMatch('x').indexOf('data-name') > 0, 'and that is the attribute searched');

console.log('');
if (failed === 0) {
	console.log('All checks passed.');
} else {
	console.log(failed + ' check(s) failed.');
	process.exit(1);
}
