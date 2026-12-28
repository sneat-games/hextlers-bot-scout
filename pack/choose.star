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

# Public board only. Income entries are (resource, roll, city commodity).
# Reward the actual ways to roll, then breadth across all our homes.
def _value(income, kinds, rolls, city):
    points, resources, numbers = 0, {}, {}
    for kind, roll, guild in income:
        ways = min(roll - 1, 13 - roll)
        points += ways * (6 if city and guild else 4)
        if kind not in kinds:
            resources[kind] = True
        if roll not in rolls:
            numbers[roll] = True
    return points + 7 * len(resources) + 3 * len(numbers)

def _map(board):
    sites, income, player = board["sites"], board["income"], board["player"]
    network, kinds, rolls, blocked = {}, {}, {}, {}
    for v, (owner, home) in enumerate(sites):
        if owner == player:
            network[v] = True
            if home:
                for kind, roll, _ in income[v]:
                    kinds[kind], rolls[roll] = True, True
        if home or owner:
            blocked[v] = True
    taken = {}
    for a, b, owner in board["roads"]:
        taken[(a,b)] = True
        if owner == player:
            network[a], network[b] = True, True

    # Only traverse unused edges into empty, previously unreached sites.
    # A corner next to a home is passable but cannot be a destination.
    outward = [[] for _ in sites]
    adjacent = {}
    for a, b in board["edges"]:
        if sites[a][1] or sites[b][1]:
            blocked[a], blocked[b] = True, True
            adjacent[a], adjacent[b] = True, True
        if (a,b) not in taken:
            if not sites[b][0] and b not in network:
                outward[a].append(b)
            if not sites[a][0] and a not in network:
                outward[b].append(a)
    values = [_value(xs, kinds, rolls, False) for xs in income]
    targets = [0 if i in blocked or i in network else n for i,n in enumerate(values)]
    # Standard allows a settlement on an owned road end with no nearby
    # home, even with our own knight there. Save its wood and brick.
    reached = [v for v in network if values[v] and sites[v][0] in (0, player) and v not in adjacent]
    # Do not plan a mutually exclusive settlement next door to one we
    # already reached. It remains legal to pass through that corner.
    for a, b in board["edges"]:
        if a in reached:
            targets[b] = 0
        if b in reached:
            targets[a] = 0
    return network, outward, values, targets, kinds, rolls, reached

# Explore up to three new edges, charging for the extra pieces. Never pay
# for a link that cannot advance to a new productive settlement.
def _route(start, end, outward, targets, stock):
    if not stock or end not in outward[start]:
        return 0
    best = targets[end]
    if not best and stock >= 2:
        for v in outward[end]:
            best = max(best, targets[v] // 2)
            if not targets[v] and stock >= 3:
                for w in outward[v]:
                    if w != end:
                        best = max(best, targets[w] // 3)
    return best

def _rank(menu, board):
    network, outward, values, targets, kinds, rolls, reached = _map(board)
    ranks = []
    save = not board["opening"] and (reached or any([m[0] == "settle" for m in menu]))
    for move in menu:
        k = move[0]
        if k in ("road", "progress-build"):
            if k == "road" and save:
                ranks.append(0)
                continue
            a, b = move[1], move[2]
            if b in network:
                a, b = b, a
            ranks.append(_route(a, b, outward, targets, board["stock"]) if a in network else 0)
        elif k in ("settle", "city", "metropolis"):
            v = move[1]
            if k != "settle" and not board["opening"]:
                # Compare the upgrade to the rest of the portfolio.
                kinds, rolls = {}, {}
                for i, site in enumerate(board["sites"]):
                    if i != v and site[0] == board["player"] and site[1]:
                        for resource, roll, _ in board["income"][i]:
                            kinds[resource], rolls[roll] = True, True
            value = values[v] if k == "settle" else _value(board["income"][v], kinds, rolls, True)
            if board["opening"]:
                # Placing here blocks this corner and its immediate neighbours.
                # Prefer sites with a viable exit for the mandatory free road.
                exits = [targets[w] for u in outward[v] for w in outward[u] if w != v and w not in outward[v]]
                if exits and max(exits):
                    value += 100 + max(exits) // 6
            ranks.append(value)
        else:
            ranks.append(0)
    return ranks

def choose(menu, level, risk, aggression, pending=False, board=None):
    if type(pending) != "bool":
        fail("invalid pending status")
    if not menu:
        fail("empty menu")
    if pending:
        if board != None and any([m[0] == "progress-build" for m in menu]):
            ranks = _rank(menu, board)
            return ranks.index(max(ranks))  # provider puts pass first
        return 0
    ranks = _rank(menu, board) if board != None else None
    best, choice = (-1, 0), 0
    for i, move in enumerate(menu):
        points = score(move[0], level, risk, aggression)
        rank = ranks[i] if ranks != None else 0
        if move[0] == "road" and ranks != None and not rank:
            continue
        key = (points, rank)
        if key > best:
            best, choice = key, i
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
    # Resolve flexible invitations into concrete counteroffers using
    # only our own surplus. Never assume a rival holds the card we ask for.
    if "flex" in offer:
        receive, pay = offer["flex"]
        if pay:
            take = [0] * 9
            for i in market["kinds"]:
                if not give[i]:
                    take[i] = min(pay, max(0, mine[i] - 1))
                    pay -= take[i]
            if pay:
                return ["pass", market["rev"], seat]
        if receive:
            choices = [i for i in market["kinds"] if not take[i]]
            if not choices:
                return ["pass", market["rev"], seat]
            give = _lot(choices[0], receive)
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
