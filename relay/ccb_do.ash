// ccb_do.ash -- the one script here that changes anything: eat a row, drink a row, or buy one.
//
// The page (relay_Consumption_Baby.ash) only ever draws. Every button on it posts here, and the answer
// is JSON the row reads to redraw itself -- what you now hold, where your organs stand, and a
// sentence to put on the row. Nothing reloads, because KoL's own results box pushes the page
// around and the row you pressed is the thing you are looking at.
//
// Every refusal says why in words meant for the row. "It didn't work" is the one answer this
// script must never give, because the reasons are all ordinary and all different: no room left,
// not your level, you hold none, it is in the closet, the mall wants more than your cap.

import <ccb_data.ash>

// What the page needs to put a row right again, whatever happened.
string ccbState(item it) {
	return "\"own\":" + ccbOwned(it)
		+ ",\"stored\":" + ccbStored(it)
		+ ",\"full\":" + my_fullness() + ",\"fullLimit\":" + fullness_limit()
		+ ",\"drunk\":" + my_inebriety() + ",\"drunkLimit\":" + inebriety_limit()
		+ ",\"meat\":" + my_meat();
}

void ccbNo(string said, item it) {
	write("{\"ok\":false,\"said\":" + ccbQuoted(said) + "," + ccbState(it) + "}");
}

void ccbYes(string said, item it) {
	write("{\"ok\":true,\"said\":" + ccbQuoted(said) + "," + ccbState(it) + "}");
}

// Put one in your hands if it is yours but filed away. A closet or display case is where your own
// food lives between runs, so refusing on an empty inventory would refuse most of the rows the
// page says you hold -- but it is a change to your stuff, so the answer says it happened.
string ccbFetchOne(item it) {
	if (it.item_amount() > 0) return "";
	if (it.closet_amount() > 0) {
		if (!take_closet(1, it)) return "FAIL:it is in your closet and KoLmafia could not take it.";
		return "Taken from your closet. ";
	}
	if (it.display_amount() > 0) {
		if (!take_display(1, it)) {
			return "FAIL:it is in your display case and KoLmafia could not take it.";
		}
		return "Taken from your display case. ";
	}
	return "FAIL:you have none in your inventory, closet or display case.";
}

void ccbConsume(item it, boolean booze) {
	int size = ccbSize(it, booze);
	if (size < 1) {
		ccbNo("That isn't " + (booze ? "booze" : "food") + " as far as KoLmafia knows.", it);
		return;
	}
	if (my_level() < it.levelreq) {
		ccbNo("Needs level " + it.levelreq + " and you are level " + my_level() + ".", it);
		return;
	}
	int room = booze ? inebriety_limit() - my_inebriety() : fullness_limit() - my_fullness();
	if (room < size) {
		ccbNo("No room: it takes " + size + " and you have " + room + " left of "
			+ (booze ? inebriety_limit() : fullness_limit()) + ".", it);
		return;
	}
	if (it.dailyusesleft == 0) {
		ccbNo("You have used your allowance of that for today.", it);
		return;
	}

	string moved = ccbFetchOne(it);
	if (moved.starts_with("FAIL:")) {
		ccbNo(moved.substring(5, moved.length()), it);
		return;
	}

	boolean did = booze ? drink(1, it) : eat(1, it);
	if (!did) {
		ccbNo(moved + "KoLmafia would not " + (booze ? "drink" : "eat")
			+ " it. The gCLI will say why.", it);
		return;
	}
	ccbYes(moved + (booze ? "Drunk" : "Eaten") + ". " + (booze ? "Drunkenness " + my_inebriety()
		+ "/" + inebriety_limit() : "Fullness " + my_fullness() + "/" + fullness_limit()) + ".",
		it);
}

void ccbBuy(item it) {
	// The cap is not optional. A Buy button that spends whatever the mall asks is a button
	// nobody can press safely, so an unset cap is a refusal rather than a default.
	int cap = form_field("cap").to_int();
	if (cap < 1) {
		ccbNo("Set the meat cap at the top of the page first, then press Buy.", it);
		return;
	}
	if (!it.tradeable) {
		ccbNo("That one can't be traded, so the mall never has it.", it);
		return;
	}
	int price = mall_price(it);
	if (price < 1) {
		ccbNo("Nobody in the mall is selling one.", it);
		return;
	}
	if (price > cap) {
		ccbNo("Cheapest is " + price + " meat, over your cap of " + cap + ".", it);
		return;
	}
	if (price > my_meat()) {
		ccbNo("Cheapest is " + price + " meat and you have " + my_meat() + ".", it);
		return;
	}
	if (buy(1, it, cap) < 1) {
		ccbNo("The mall did not sell one at " + cap + " meat or less.", it);
		return;
	}
	ccbYes("Bought one for " + price + " meat.", it);
}

void main() {
	// The page hands its own hash back. KoLmafia's relay server already answers 401 to a request
	// whose pwd is not the session's, so this rarely fires -- it is here because these buttons
	// spend meat and consume things, and that check is the relay's to change, not ours.
	if (form_field("pwd") != my_hash()) {
		write("{\"ok\":false,\"said\":\"Stale page. Reload the Consumption page.\"}");
		return;
	}

	item it = form_field("id").to_int().to_item();
	if (it == $item[none]) {
		write("{\"ok\":false,\"said\":\"No such item. Reload the Consumption page.\"}");
		return;
	}
	boolean booze = form_field("organ") == "booze";

	switch (form_field("action")) {
	case "consume":
		ccbConsume(it, booze);
		return;
	case "buy":
		ccbBuy(it);
		return;
	}
	ccbNo("The page asked for something this script doesn't do.", it);
}
