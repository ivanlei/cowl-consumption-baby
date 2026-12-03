/* ccb.js -- the Consumption page's behaviour: tabs, filters, sorting, the description popover,
 * and the two buttons on a row.
 *
 * The page arrives drawn. Nothing here builds a row, and filtering sets one class on a wrapper
 * and lets ccb.css do the hiding, because there are getting on for two thousand rows and this
 * page gets read on a tablet. Sorting is the only thing that touches the rows themselves, and it
 * does it in one pass into a fragment rather than a move per row.
 */
/* The parts that need no document are out here, and exported when something requires this file,
 * so `node tests/ccb.test.js` can check them without a browser. Everything below needs a document
 * and only runs in one. */
var ccbPure = (function () {
	'use strict';

	// Quality sorts by KoL's own order rather than alphabetically, which would put awesome before
	// crappy and EPIC in the middle. The four grades above EPIC share one key, "above".
	var QUALITY = ['crappy', 'decent', 'good', 'awesome', 'epic', 'above', 'drippy', 'quest',
		'unknown'];

	// `row` is anything with getAttribute: an element on the page, a stand-in in a test.
	function keyOf(row, sort) {
		if (sort === 'name') return (row.getAttribute('data-name') || '').toLowerCase();
		if (sort === 'q') return QUALITY.indexOf(row.getAttribute('data-q'));
		var n = parseFloat(row.getAttribute('data-' + sort));
		return isNaN(n) ? 0 : n;
	}

	// Ties break by name, so two equal rows keep their order between sorts instead of swapping.
	function compare(a, b, sort, up) {
		var x = keyOf(a, sort), y = keyOf(b, sort);
		if (x < y) return up ? -1 : 1;
		if (x > y) return up ? 1 : -1;
		var an = keyOf(a, 'name'), bn = keyOf(b, 'name');
		return an < bn ? -1 : an > bn ? 1 : 0;
	}

	// The selector that finds a name. Out here with the ranking because what makes it right is
	// one line of escaping, and a selector that will not parse throws on every keystroke: inside
	// a quoted attribute value, a backslash and a quote are the two characters that can end the
	// string early, and a name the page carries can hold either.
	function nameMatch(term) {
		var safe = term.replace(/\\/g, '\\\\').replace(/"/g, '\\"');
		return '.ccb-row[data-name*="' + safe + '" i]';
	}

	return { QUALITY: QUALITY, keyOf: keyOf, compare: compare, nameMatch: nameMatch };
})();

if (typeof module !== 'undefined' && module.exports) module.exports = ccbPure;

if (typeof document !== 'undefined') (function () {
	'use strict';

	var WIKI = 'https://wiki.kingdomofloathing.com/index.php?go=Go&search=';
	var panes = {
		food: document.getElementById('ccb-pane-food'),
		booze: document.getElementById('ccb-pane-booze')
	};
	var said = document.getElementById('ccb-said');

	function wraps() {
		return [document.getElementById('ccb-wrap-food'), document.getElementById('ccb-wrap-booze')];
	}

	function tell(line, text, ok) {
		line.textContent = text || '';
		line.classList.toggle('ccb-is-bad', text ? ok === false : false);
		line.classList.toggle('ccb-is-ok', text ? ok === true : false);
	}

	/* --- Tabs ------------------------------------------------------------------ */
	document.getElementById('ccb-tabs').addEventListener('click', function (e) {
		var tab = e.target.closest('.ccb-tab');
		if (!tab) return;
		var want = tab.getAttribute('data-tab');
		Array.prototype.forEach.call(this.querySelectorAll('.ccb-tab'), function (t) {
			var on = t === tab;
			t.classList.toggle('ccb-on', on);
			t.setAttribute('aria-selected', on ? 'true' : 'false');
		});
		Object.keys(panes).forEach(function (key) {
			if (panes[key]) panes[key].hidden = key !== want;
		});
	});

	/* --- Filters ---------------------------------------------------------------
	 * A quality tick SHOWS, which is what its group's heading says, so every box starts ticked
	 * and unticking one takes that quality off the page. The stylesheet still works in
	 * ccb-hide-<key>, so this is where the two meet: an unticked box becomes that class. The
	 * "show only" ticks below run the other way round and add a class when ticked, which is why
	 * they are read separately rather than by one loop over every box in the panel.
	 *
	 * Both tabs carry the same filters: finding that "crappy" is still hidden over on the other
	 * tab is worse than having to untick it once.
	 */
	var panel = document.getElementById('ccb-filters-panel');
	var badge = document.getElementById('ccb-badge');
	var filtersButton = document.getElementById('ccb-filters');

	filtersButton.addEventListener('click', function () {
		panel.hidden = !panel.hidden;
		filtersButton.classList.toggle('ccb-open', !panel.hidden);
	});

	function applyFilters() {
		var hide = [], only = [];
		Array.prototype.forEach.call(panel.querySelectorAll('.ccb-show'), function (box) {
			if (!box.checked) hide.push(box.value);
		});
		Array.prototype.forEach.call(panel.querySelectorAll('.ccb-only'), function (box) {
			if (box.checked) only.push(box.value);
		});
		wraps().forEach(function (wrap) {
			if (!wrap) return;
			Array.prototype.slice.call(wrap.classList).forEach(function (c) {
				if (c.indexOf('ccb-hide-') === 0 || c.indexOf('ccb-only-') === 0) {
					wrap.classList.remove(c);
				}
			});
			hide.forEach(function (q) { wrap.classList.add('ccb-hide-' + q); });
			only.forEach(function (o) { wrap.classList.add('ccb-only-' + o); });
		});
		// The badge counts what is being left out, not how many boxes are ticked: with the
		// qualities starting all-ticked, counting ticks would read 9 on a page filtering
		// nothing at all.
		var n = hide.length + only.length;
		badge.textContent = n;
		badge.hidden = n === 0;
	}

	panel.addEventListener('change', applyFilters);

	// Once at load: a browser restores a form's ticks across a reload, and with the qualities
	// defaulting to ticked that restore can arrive with some already off.
	applyFilters();

	/* --- Find by name -----------------------------------------------------------
	 * One rule in a <style> element rather than a class written onto every row: the browser's
	 * own selector engine does the matching, so a keystroke is a single style change and not
	 * 1,747 DOM writes. Same reason the quality filters are CSS -- this page is read on a tablet.
	 *
	 * [data-name*="..." i] is the whole of it: data-name carries the plain name already, and the
	 * i flag is what makes the match case-insensitive without lower-casing anything first.
	 */
	var find = document.getElementById('ccb-find');
	var findStyle = document.head.appendChild(document.createElement('style'));

	function applyFind() {
		var term = (find.value || '').trim();
		var match = ccbPure.nameMatch(term);
		try {
			document.querySelector(match);
		} catch (e) {
			// Nothing a person can type should reach here, but a selector that will not parse
			// would throw on every keystroke and leave the page filtered by the last good one.
			return;
		}
		findStyle.textContent = term === '' ? '' : '.ccb-row:not(' + match + ') { display: none; }';
		Object.keys(panes).forEach(function (key) {
			var pane = panes[key];
			if (!pane) return;
			var line = pane.querySelector('.ccb-found');
			if (!line) return;
			if (term === '') {
				line.hidden = true;
				return;
			}
			// Counted rather than inferred: this says how many are NAMED like that, which is not
			// the same as how many are on show, since the quality ticks hide rows as well.
			var n = pane.querySelectorAll(match).length;
			line.hidden = false;
			line.textContent = n === 0
				? 'Nothing here is named like that.'
				: n + (n === 1 ? ' is named' : ' are named') + ' like that.';
		});
	}

	find.addEventListener('input', applyFind);
	find.addEventListener('keydown', function (e) {
		// Escape empties the field wherever the browser does not do it for us.
		if (e.key === 'Escape' && find.value !== '') {
			find.value = '';
			applyFind();
		}
	});
	// Once at load, for the same reason the filters run once: a browser restores what was typed.
	applyFind();

	/* --- Sorting ---------------------------------------------------------------
	 * One pass into a fragment rather than a move per row, which is what keeps a table of a
	 * thousand rows from stuttering on a tablet.
	 */
	function sortPane(pane, sort, up) {
		var body = pane.querySelector('tbody');
		var rows = Array.prototype.slice.call(body.querySelectorAll('.ccb-row'));
		rows.sort(function (a, b) { return ccbPure.compare(a, b, sort, up); });
		var frag = document.createDocumentFragment();
		rows.forEach(function (r) { frag.appendChild(r); });
		body.appendChild(frag);
	}

	Object.keys(panes).forEach(function (key) {
		var pane = panes[key];
		if (!pane) return;
		// The page arrives sorted by adv per organ, biggest first (see ccbPane), and its heading
		// already carries ccb-sorted, so the state starts there: a first click on that heading
		// flips it rather than re-applying the order it is already in.
		var state = { sort: 'per', up: false };
		function head(th) {
			var sort = th.getAttribute('data-sort');
			// Text reads naturally A-Z first; a number reads best biggest-first.
			var up = state.sort === sort ? !state.up : (sort === 'name' || sort === 'q');
			state.sort = sort;
			state.up = up;
			Array.prototype.forEach.call(pane.querySelectorAll('.ccb-th'), function (other) {
				other.classList.toggle('ccb-sorted', other === th);
				other.classList.toggle('ccb-up', other === th && up);
			});
			sortPane(pane, sort, up);
		}
		pane.addEventListener('click', function (e) {
			var th = e.target.closest('.ccb-th');
			if (th) head(th);
		});
		pane.addEventListener('keydown', function (e) {
			if (e.key !== 'Enter' && e.key !== ' ') return;
			var th = e.target.closest('.ccb-th');
			if (th) { e.preventDefault(); head(th); }
		});
	});

	/* --- The popover -----------------------------------------------------------
	 * What the thing is: the game's own description card, the numbers this page already has, and
	 * the wiki link. The description comes from KoL's desc_item.php through the relay, once per
	 * item and then kept, and its markup is stripped of anything that could run.
	 */
	var pop = document.createElement('div');
	pop.className = 'ccb-pop';
	pop.hidden = true;
	document.body.appendChild(pop);
	var descriptions = {};

	function clean(html) {
		var holder = document.createElement('div');
		holder.innerHTML = html;
		Array.prototype.forEach.call(holder.querySelectorAll('script, style'), function (n) {
			n.parentNode.removeChild(n);
		});
		Array.prototype.forEach.call(holder.querySelectorAll('*'), function (n) {
			Array.prototype.slice.call(n.attributes).forEach(function (a) {
				if (a.name.indexOf('on') === 0 || a.value.indexOf('javascript:') === 0) {
					n.removeAttribute(a.name);
				}
			});
			if (n.tagName === 'A') {
				n.setAttribute('target', '_blank');
				n.setAttribute('rel', 'noreferrer');
			}
		});
		return holder.innerHTML;
	}

	function place(anchor) {
		var box = anchor.getBoundingClientRect();
		pop.style.left = Math.max(4, Math.min(box.left + window.scrollX,
			window.scrollX + document.documentElement.clientWidth - pop.offsetWidth - 8)) + 'px';
		pop.style.top = (box.bottom + window.scrollY + 4) + 'px';
	}

	function openPop(img) {
		var row = img.closest('.ccb-row');
		var name = row.getAttribute('data-name');
		var descid = row.getAttribute('data-descid');
		var booze = row.closest('.ccb-pane') === panes.booze;
		function cell(key) { return row.getAttribute('data-' + key); }

		pop.innerHTML = '';
		var head = document.createElement('div');
		head.className = 'ccb-pop-head';
		var pic = document.createElement('img');
		pic.src = '/images/itemimages/' + cell('img');
		pic.alt = name;
		var title = document.createElement('span');
		title.className = 'ccb-pop-name ccb-q-' + cell('q');
		title.textContent = name;
		head.appendChild(pic);
		head.appendChild(title);
		pop.appendChild(head);

		var list = document.createElement('dl');
		[
			['Level', cell('lvl')],
			[booze ? 'Drunkenness' : 'Fullness', cell('size')],
			['Adventures', parseFloat(cell('adv')) > 0 ? cell('adv') : 'not recorded'],
			[booze ? 'Adv per drunk' : 'Adv per full', parseFloat(cell('per')) > 0 ? cell('per') : '\u2014'],
			['Quality', row.querySelector('.ccb-q').textContent],
			['You hold', cell('own') + ' (inventory, closet, display case)'],
			['In storage', cell('stored')],
			['Consumed, ever', parseInt(cell('had'), 10) > 0 ? cell('had') : 'never']
		].forEach(function (pair) {
			var dt = document.createElement('dt');
			dt.textContent = pair[0];
			var dd = document.createElement('dd');
			dd.textContent = pair[1];
			list.appendChild(dt);
			list.appendChild(dd);
		});
		pop.appendChild(list);

		var body = document.createElement('div');
		body.className = 'ccb-pop-desc';
		body.textContent = 'Reading the description\u2026';
		pop.appendChild(body);

		var link = document.createElement('a');
		link.className = 'ccb-pop-wiki';
		link.href = WIKI + encodeURIComponent(name);
		link.target = '_blank';
		link.rel = 'noreferrer';
		link.textContent = 'On the wiki \u2197';
		pop.appendChild(link);

		pop.hidden = false;
		place(img);

		function show(html) {
			body.innerHTML = html;
			place(img);
		}
		if (descriptions[descid] !== undefined) {
			show(descriptions[descid]);
			return;
		}
		fetch('/desc_item.php?whichitem=' + encodeURIComponent(descid), { credentials: 'same-origin' })
			.then(function (r) { return r.text(); })
			.then(function (text) {
				var holder = document.createElement('div');
				holder.innerHTML = text;
				var quote = holder.querySelector('#description blockquote');
				descriptions[descid] = quote ? clean(quote.innerHTML)
					: 'KoL gave no description for this one.';
				show(descriptions[descid]);
			})
			.catch(function () { show('Could not read the description.'); });
	}

	document.addEventListener('click', function (e) {
		var img = e.target.closest('.ccb-img');
		if (img) { openPop(img); return; }
		if (!pop.hidden && !pop.contains(e.target)) pop.hidden = true;
	});
	document.addEventListener('keydown', function (e) {
		if (e.key === 'Escape') pop.hidden = true;
	});

	/* --- Eat, drink and buy ----------------------------------------------------
	 * One request, and the row redraws itself from the answer. Nothing reloads: KoL's own
	 * results box moves the page under you, and the row you pressed is what you are looking at.
	 */
	function redraw(row, answer) {
		if (typeof answer.own === 'number') {
			row.setAttribute('data-own', answer.own);
			row.querySelector('.ccb-own').textContent = answer.own;
			if (answer.own > 0) row.setAttribute('data-have', '1');
			else row.removeAttribute('data-have');
			var buy = row.querySelector('.ccb-buy');
			if (answer.own > 0 && buy) buy.parentNode.removeChild(buy);
		}
		if (typeof answer.stored === 'number') row.setAttribute('data-stored', answer.stored);
	}

	function bumpHad(row) {
		var had = parseInt(row.getAttribute('data-had'), 10) || 0;
		row.setAttribute('data-had', had + 1);
		row.removeAttribute('data-never');
		row.querySelector('.ccb-had').textContent = had + 1;
	}

	function act(row, action, booze) {
		var line = row.querySelector('.ccb-rowsaid');
		var buttons = row.querySelectorAll('.ccb-go');
		Array.prototype.forEach.call(buttons, function (b) { b.disabled = true; });
		tell(line, 'Asking KoLmafia\u2026', null);

		var body = new URLSearchParams();
		body.set('pwd', window.ccbPwd);
		body.set('action', action);
		body.set('id', row.getAttribute('data-id'));
		body.set('organ', booze ? 'booze' : 'food');
		body.set('cap', (document.getElementById('ccb-cap').value || '').trim());

		fetch('/ccb_do.ash', {
			method: 'POST',
			credentials: 'same-origin',
			headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
			body: body.toString()
		})
			.then(function (r) {
				// KoLmafia answers a request whose pwd is not the session's with a 401 and a
				// single space, before ccb_do.ash runs at all, so this is what a page left open
				// across a relogin looks like -- not a server that has gone away.
				if (r.status === 401) throw new Error('stale');
				return r.json();
			})
			.then(function (answer) {
				tell(line, answer.said, answer.ok);
				redraw(row, answer);
				if (answer.ok && action === 'consume') bumpHad(row);
				if (typeof answer.full === 'number') {
					tell(said, 'Fullness ' + answer.full + '/' + answer.fullLimit
						+ ', drunkenness ' + answer.drunk + '/' + answer.drunkLimit
						+ ', ' + answer.meat.toLocaleString() + ' meat.', null);
				}
			})
			.catch(function (e) {
				tell(line, e && e.message === 'stale'
					? 'This page is older than your KoLmafia session. Reload it.'
					: 'KoLmafia did not answer. Is it still running?', false);
			})
			.then(function () {
				Array.prototype.forEach.call(row.querySelectorAll('.ccb-go'), function (b) {
					b.disabled = false;
				});
			});
	}

	Object.keys(panes).forEach(function (key) {
		var pane = panes[key];
		if (!pane) return;
		pane.addEventListener('click', function (e) {
			var button = e.target.closest('.ccb-go');
			if (!button) return;
			var row = button.closest('.ccb-row');
			act(row, button.classList.contains('ccb-buy') ? 'buy' : 'consume', key === 'booze');
		});
	});

	applyFilters();
})();
