# specscore:implements feature/scout#req:choose
def score(kind, level, risk, aggression):
    return {
        "wait": 1, "timber": 9, "wall": 9, "discard": 1, "trade": 0, "remove": 0, "road": 5 + 2 * risk,
        "farm": 10, "improve": 10, "settle": 11, "city": 8 + 2 * level, "metropolis": 9 + 2 * level,
        "recruit": 3 + 2 * aggression, "promote": 4 + 2 * aggression, "activate": 4 + 2 * aggression,
        "progress-play": 8,
        "move": 1, "attack": 9 + 4 * aggression,
        "capture": 6 + 3 * aggression, "defeat": 5 + 3 * aggression,
    }[kind]

def choose(menu, level, risk, aggression, pending=False):
    if type(pending) != "bool":
        fail("invalid pending status")
    if not menu:
        fail("empty menu")
    if pending:
        return 0
    best, choice = -1, 0
    for i, move in enumerate(menu):
        points = score(move[0], level, risk, aggression)
        if points > best:
            best, choice = points, i
    return choice

# specscore:implements feature/scout#req:market
# The host supplies only enabled kinds, public quotes, addressed terms and
# Scout's own hand. All terms below are from the active player's perspective.
# Reserve enough for a road plus a settlement or for a city.
TARGET = [2, 3, 2, 1, 2, 1]
PRIORITY = [0, 1, 4, 5, 2, 3]
CARDS = range(9)

def _lot(kind, n):
    return [n if i == kind else 0 for i in CARDS]

def _propose(view):
    market, mine = view["market"], view["mine"]
    for move in view["menu"]:
        if move[0] in ("settle", "city", "metropolis", "farm", "improve", "wall", "discard", "attack", "defeat", "capture"):
            return None
    want, pay, spare = None, None, 0
    for i in PRIORITY:
        if i not in market["kinds"]:
            continue
        target = TARGET[i]
        if mine[i] < target and want == None:
            want = i
        if mine[i] - target > spare:
            pay, spare = i, mine[i] - target
    if pay == None or want == None:
        return None
    rate = market["rates"][pay]
    if view["partners"] and market["sent"] == 0:
        return ["offer", market["rev"], _lot(pay, 1), _lot(want, 1), view["partners"]]
    if rate in (2, 3, 4) and spare >= rate:
        return ["bank", market["rev"], _lot(pay, rate), _lot(want, 1)]
    return None

def _respond(mine, seat, market, offer):
    give, take = offer["give"], offer["take"]
    gain, cost, spare = 0, 0, True
    benefit, payment = None, None
    for i in CARDS:
        gain += give[i]
        cost += take[i]
        if take[i] and mine[i] <= take[i]:
            spare = False
        if give[i] and benefit == None:
            benefit = i
        if take[i] and mine[i] > 1 and payment == None:
            payment = i
    if benefit == None or payment == None:
        return ["pass", market["rev"], seat]
    if gain >= cost and spare:
        return ["reply", market["rev"], seat, give, take]
    # Counter with a single card on each side, preserving the original kinds.
    return ["reply", market["rev"], seat, _lot(benefit, 1), _lot(payment, 1)]

def _resolve(mine, market, offer):
    answers = offer["replies"]
    if any([str(peer) not in answers for peer in offer["peers"]]):
        return None
    # Our own proposal always asks for one card and pays in one kind. A
    # counter must still supply that card and cost less than the bank.
    winner, best = None, 5
    for peer in offer["peers"]:
        reply = answers[str(peer)]
        if reply == None:
            continue
        give, take = reply
        valid, price = True, 0
        for i in CARDS:
            if take[i] < offer["take"][i]:
                valid = False
            if give[i]:
                if not offer["give"][i] or i >= len(TARGET) or give[i] >= market["rates"][i] or mine[i] < TARGET[i] + give[i]:
                    valid = False
                price += give[i]
        if valid and price > 0 and price < best:
            winner, best = peer, price
    if winner != None:
        return ["accept", market["rev"], winner]
    return ["cancel", market["rev"]]

def trade(view, level, risk, aggression):
    seat, market = view["seat"], view["market"]
    offer = market["offer"]
    if seat == view["active"]:
        if offer == None:
            return _propose(view)
        return _resolve(view["mine"], market, offer)
    if offer != None and seat in offer["peers"] and str(seat) not in offer["replies"]:
        return _respond(view["mine"], seat, market, offer)
    return None
