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

def _seat_value(view, key, seat):
    values = view.get(key, [])
    return values[seat] if seat < len(values) else 0

def _winning(view, seat):
    goal = view.get("goal", 0)
    return goal > 0 and _seat_value(view, "scores", seat) + 1 >= goal

def _sole_win(view):
    seat = view["seat"]
    score_after = _seat_value(view, "scores", seat) + 1
    return (_winning(view, seat) and
            all([n < score_after for i, n in enumerate(view.get("scores", [])) if i != seat]))

def _build_sites(board):
    player, sites = board["player"], board["sites"]
    adjacent = [[] for _ in sites]
    blocked = {}
    for a, b in board["edges"]:
        adjacent[a].append(b)
        adjacent[b].append(a)
        if sites[a][1] or sites[b][1]:
            blocked[a], blocked[b] = True, True
    ends = [{} for _ in sites]
    for a, b, owner in board["roads"]:
        ends[a][owner], ends[b][owner] = True, True
    legal = [e if not owner else {owner: True} if owner in e else {} for (owner, _), e in zip(sites, ends)]
    villages, upgrades, rivals, builds = [], {"city": [], "metropolis": []}, {}, {}
    expansion = board.get("mode") == "expansion"
    metropolis_unlocked = board.get("metropolisUnlocked", False)
    for v, (owner, home) in enumerate(sites):
        if home == 1:
            builds.setdefault(owner, {})["city"] = True
            if owner == player:
                upgrades["city"].append(v)
        elif expansion and home == 2 and (owner != player or metropolis_unlocked):
            builds.setdefault(owner, {})["metropolis"] = True
            if owner == player:
                upgrades["metropolis"].append(v)
        if home or v in blocked:
            continue
        for seat in legal[v]:
            builds.setdefault(seat, {})["settle"] = True
        if player not in legal[v]:
            continue
        villages.append(v)
        opponents = {}
        for u in [v] + adjacent[v]:
            if u not in blocked and not sites[u][1]:
                for seat in legal[u]:
                    if seat != player:
                        opponents[seat] = True
        rivals[v] = opponents
    return villages, upgrades, rivals, builds

def _coverage(board):
    kinds, rolls = {}, {}
    for v, (owner, home) in enumerate(board["sites"]):
        if owner == board["player"] and home:
            for kind, roll, _ in board["income"][v]:
                kinds[kind], rolls[roll] = True, True
    return kinds, rolls

def _development_value(board, kind, v, kinds, rolls, rivals):
    income = board["income"][v]
    if kind == "settle":
        # A nearby rival can deny this yield by settling first.
        return _value(income, kinds, rolls, False) + (8 if rivals else 0)
    # Upgrade adds only the second unit of production to an existing home.
    return _value(income, kinds, rolls, True)

def _compare_builds(menu, board):
    _, _, rivals, _ = _build_sites(board)
    kinds, rolls = _coverage(board)
    best, choice = (-1, -1), 0
    for i, move in enumerate(menu):
        kind = move[0]
        if kind in ("settle", "city"):
            v = move[1]
            key = (_development_value(board, kind, v, kinds, rolls, rivals.get(v)), int(kind == "city"))
            if key > best:
                best, choice = key, i
    return choice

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
    scores = [score(m[0], level, risk, aggression) for m in menu]
    placed = board != None and not board["opening"] and "cost" in board
    buildings = {m[0]: True for m in menu if m[0] in ("settle", "city", "metropolis")} if placed else {}
    if buildings and _winning(board, board["player"]):
        if "settle" in buildings and "city" in buildings:
            return _compare_builds(menu, board)
        return _first_build(menu)
    preferred = _compare_builds(menu, board) if "settle" in buildings and "city" in buildings else -1
    ranks = _rank(menu, board) if board != None else None
    best, choice = (-1, 0), 0
    for i, (move, points) in enumerate(zip(menu, scores)):
        rank = ranks[i] if ranks != None else 0
        if move[0] == "road" and ranks != None and not rank:
            continue
        if preferred >= 0 and move[0] in ("settle", "city"):
            if i != preferred:
                continue
            points = max(score("city", level, risk, aggression), score("settle", level, risk, aggression))
        key = (points, rank)
        if key > best:
            best, choice = key, i
    return choice

def _first_build(menu):
    for i, move in enumerate(menu):
        if move[0] in ("settle", "city", "metropolis"):
            return i
    return 0

# specscore:implements feature/scout#req:market
# The host supplies only enabled kinds, public quotes, addressed terms and
# Scout's own hand. All terms below are from the active player's perspective.
# Reserve enough for a road plus a settlement or for a city.
TARGET = [2, 3, 2, 1, 2, 1]
PRIORITY = [0, 1, 4, 5, 2, 3]
CARDS = range(9)
BUILD_NOW = ("settle", "city", "metropolis", "farm", "improve", "wall", "discard", "attack", "defeat", "capture")

def _lot(kind, n):
    return [n if i == kind else 0 for i in CARDS]

def _propose(view):
    market, mine = view["market"], view["mine"]
    for move in view["menu"]:
        if move[0] in BUILD_NOW:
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

def _resolve(mine, market, offer, view=None, rivals={}, builds={}):
    answers = offer["replies"]
    if any([str(peer) not in answers for peer in offer["peers"]]):
        return None
    # Our own proposal always asks for one card and pays in one kind. A
    # counter must still supply that card and cost less than the bank.
    winner, best = None, None
    for peer in offer["peers"]:
        reply = answers[str(peer)]
        if reply == None:
            continue
        give, take = reply
        if view != None and _avoid_partner(view, peer, give, take, builds, False):
            continue
        valid, price = True, 0
        for i in CARDS:
            if take[i] < offer["take"][i]:
                valid = False
            if give[i]:
                if not offer["give"][i] or i >= len(TARGET) or give[i] >= market["rates"][i] or mine[i] < TARGET[i] + give[i]:
                    valid = False
                price += give[i]
        if valid and 0 < price and price < 5:
            key = (-price,) if view == None else (-_leader_risk(view, peer), -price, peer not in rivals, -_seat_value(view, "scores", peer), -peer)
            if best == None or key > best:
                winner, best = peer, key
    if winner != None:
        return ["accept", market["rev"], winner]
    return ["cancel", market["rev"]]

def _count(lot):
    total = 0
    for n in lot:
        total += n
    return total

def _deficit(mine, cost):
    return [max(0, n - mine[i]) for i, n in enumerate(cost)]

def _plans(view):
    board, costs, mine = view["board"], view["cost"], view["mine"]
    sites, upgrades, rivals, builds = _build_sites(board)
    kinds, rolls = _coverage(board)
    plans = []
    for kind, choices in (("settle", sites), ("city", upgrades["city"]), ("metropolis", upgrades["metropolis"])):
        if not choices or kind not in costs:
            continue
        cost = list(costs[kind])
        cost += [0] * (len(CARDS) - len(cost))
        value = max([_development_value(board, kind, v, kinds, rolls, rivals.get(v)) for v in choices])
        want = _deficit(mine, cost)
        plans.append((value, cost, want, _count(want)))
    competitors = {peer: True for opponents in rivals.values() for peer in opponents}
    return plans, competitors, builds

def _helps_build(view, peer, give, take, builds, only_settlement=False):
    unknown = view["totals"][peer] - _count(take)
    costs = view.get("opponentCost", view["cost"])
    for kind in builds.get(peer, {}):
        cost = costs.get(kind)
        if cost and (not only_settlement or kind == "settle"):
            missing = _count(_deficit(give, cost))
            if missing < _count(cost) and missing <= unknown:
                return True
    return False

def _leader_risk(view, peer):
    points, goal = _seat_value(view, "scores", peer), view.get("goal", 0)
    gap = points - _seat_value(view, "scores", view["seat"])
    if not goal or 3 * points < 2 * goal or gap < 2:
        return 0
    field = max([n for i, n in enumerate(view["scores"]) if i != peer])
    if points < field:
        return 0
    return 1 + gap // 2 + points - field

def _avoid_partner(view, peer, give, take, builds, wins):
    if wins:
        return False
    if _winning(view, peer):
        return True
    risk = _leader_risk(view, peer)
    if risk >= 4 and view["goal"] - _seat_value(view, "scores", peer) <= 2:
        return True
    return risk > 0 and _helps_build(view, peer, give, take, builds)

def _surplus(mine, cost, kinds):
    return [max(0, mine[i] - cost[i]) if i < len(TARGET) and i in kinds else 0 for i in CARDS]

def _resource_weights(view):
    board, market = view["board"], view["market"]
    weights = [4, 4, 4, 4, 4, 3, 5, 5, 5]
    if board.get("mode") == "expansion":
        weights[4] += 2
    income = [0] * len(CARDS)
    for v, (owner, home) in enumerate(board["sites"]):
        if owner == view["seat"] and home:
            for kind, roll, _ in board["income"][v]:
                income[kind] += home * min(roll - 1, 13 - roll)
    peak = max(income)
    if len([n for n in income if n]) >= 2:
        for i in market["kinds"]:
            if i < len(TARGET):
                if not income[i]:
                    weights[i] += 3
                elif 3 * income[i] <= peak:
                    weights[i] += 1
    if view["seat"] == view["active"]:
        for i, rate in enumerate(market.get("rates", [])):
            if rate in (2, 3) and view["mine"][i] >= rate:
                weights[i] += 4 - rate
    return weights

def _marginal(weight, available):
    return weight - min(2, max(0, available - 1))

def _payment(spare, price, weights):
    give, left = [0] * len(CARDS), spare[:]
    for _ in range(price):
        choices = [(_marginal(weights[i], n), -n, i) for i, n in enumerate(left) if n]
        if not choices:
            return None
        _, _, i = min(choices)
        give[i] += 1
        left[i] -= 1
    return give

def _worth_paying(give, take, available, weights):
    paid, benefit, dearest = 0, 0, 0
    for i in CARDS:
        n = give[i]
        benefit += weights[i] * take[i]
        if n:
            left = available[i] - n
            abundant = min(n, max(0, available[i] - 2))
            one_spare = int(left <= 1 and available[i] >= 2)
            paid += n * weights[i] - 2 * abundant - one_spare
            dearest = max(dearest, _marginal(weights[i], left + 1))
    return dearest < 6 or paid <= benefit + 2

def _peer_price(wanted, ours, theirs):
    step = 1 if ours >= theirs + 3 else -1 if theirs >= ours + 3 else 0
    return max(1, min(3, wanted + step))

def _opening_price(wanted):
    return max(1, wanted - 1)

def _price_ceiling(view, wanted, received, ours, theirs, wins):
    limit = _seat_value(view, "limits", view["seat"])
    # A three-for-two that funds a build may shed the last exposed card.
    sheds_exposure = wanted == 2 and received == 2 and limit > 0 and ours - 1 == limit
    return 3 if wins or sheds_exposure else max(2, _peer_price(wanted, ours, theirs))

def _discard_risk(view, seat, before, after):
    limit = _seat_value(view, "limits", seat)
    if limit <= 0 or after <= limit or after <= before:
        return 0
    return after // 2 - (before // 2 if before > limit else 0)

def _bank_plan(market, spare, want, wanted):
    rates = market.get("rates", [])
    sources = sorted([(rate, i) for i, rate in enumerate(rates) if rate in (2, 3, 4) and spare[i] >= rate])
    price, first = 0, None
    for rate, i in sources:
        bought = min(wanted, spare[i] // rate)
        if bought:
            if first == None:
                j = _first_kind(want)
                n = min(bought, want[j])
                first = ["bank", market["rev"], _lot(i, rate * n), _lot(j, n)]
            price += rate * bought
            wanted -= bought
    return (price if wanted == 0 else 0), first

def _first_kind(lot):
    for i, n in enumerate(lot):
        if n:
            return i
    return 0

def _safe_audience(view, peers, give, take, builds, wins):
    audience, level = [], None
    price, wanted, ours = _count(give), _count(take), _count(view["mine"])
    for peer in peers:
        theirs = view["totals"][peer]
        if theirs < wanted or price > _price_ceiling(view, wanted, wanted, ours, theirs, wins):
            continue
        if _avoid_partner(view, peer, give, take, builds, wins):
            continue
        risk = _leader_risk(view, peer)
        if level == None or risk < level:
            audience, level = [], risk
        if risk == level:
            audience.append(peer)
    return audience

def _propose_public(view, plans, rivals, builds):
    market, mine, peers = view["market"], view["mine"], view["partners"]
    candidates = [p for p in plans if p[3] in (1, 2, 3) and not any(p[2][len(TARGET):])]
    wins = _sole_win(view)
    if not candidates:
        legacy = _propose(dict(view, partners = []) if market.get("used", []) else view)
        if legacy == None or legacy[0] != "offer":
            return legacy
        audience = _safe_audience(view, peers, legacy[2], legacy[3], builds, False)
        return legacy[:4] + [audience] if audience else _propose(dict(view, partners = []))
    best, target, bank_key, bank = None, None, None, None
    sent = market["sent"]
    can_post = sent < 3 and not market.get("used", [])
    weights = _resource_weights(view)
    for value, cost, want, wanted in candidates:
        if any([want[i] and i not in market["kinds"] for i in CARDS]):
            continue
        spare = _surplus(mine, cost, market["kinds"])
        bank_price, fallback = _bank_plan(market, spare, want, wanted)
        if fallback != None:
            key = (bool(bank_price), value)
            if bank_key == None or key > bank_key:
                bank_key, bank = key, fallback
        opening = _opening_price(wanted)
        if not can_post or (bank_price and opening >= bank_price):
            continue
        give = _payment(spare, opening, weights)
        if give == None:
            continue
        audience = _safe_audience(view, peers, give, want, builds, wins)
        if not audience:
            continue
        preference = max([(p not in rivals, -_seat_value(view, "scores", p)) for p in audience])
        key = (-_leader_risk(view, audience[0]), value, preference, -opening)
        if best == None or key > best:
            best, target = key, (want, spare, opening, bank_price, audience, give)
    if target != None:
        want, spare, opening, quote, audience, give = target
        if not sent:
            return ["offer", market["rev"], give, want, audience]
        price = opening + sent
        if price <= 3 and (not quote or price < quote):
            give = _payment(spare, price, weights)
            if give != None and (wins or _worth_paying(give, want, spare, weights)):
                audience = _safe_audience(view, audience, give, want, builds, wins)
                if audience:
                    return ["offer", market["rev"], give, want, audience]
    return bank

def _valid_terms(give, take, kinds):
    return (len(give) == len(CARDS) and len(take) == len(CARDS) and any(give) and any(take) and
            all([not (give[i] and take[i]) and (i in kinds or not (give[i] or take[i])) for i in CARDS]))

def _after(mine, pay, receive):
    if any([mine[i] < n for i, n in enumerate(pay)]):
        return None
    return [n - pay[i] + receive[i] for i, n in enumerate(mine)]

def _safe_reply(view, give, take, plans, rivals, builds, weights):
    market, mine, seat = view["market"], view["mine"], view["seat"]
    if not _valid_terms(give, take, market["kinds"]):
        return False
    after = _after(mine, take, give)
    if after == None:
        return False
    active = view["active"]
    if _avoid_partner(view, active, take, give, builds, False):
        return False
    if active in rivals and _helps_build(view, active, take, give, builds, only_settlement=True):
        return False
    funded, progress = False, False
    for _, cost, _, missing in plans:
        remaining = _count(_deficit(after, cost))
        if not missing and remaining:
            return False  # keep every already affordable settlement or upgrade
        funded = funded or (missing and not remaining)
        progress = progress or remaining < missing
    gain, price, ours = _count(give), _count(take), _count(mine)
    if funded and price <= gain + 1:
        return True
    net = gain - price
    risk = _discard_risk(view, seat, ours, ours + net)
    # A seven has probability 1/6 on the next roll. Allow a generous
    # offer to cover that expected loss, staying conservative at +1.
    if risk and (net < 2 or risk >= 6 * net):
        return False
    if any([take[i] and mine[i] <= take[i] for i in CARDS]):
        return False
    if not _worth_paying(take, give, mine, weights):
        return False
    theirs = view["totals"][view["active"]]
    return gain >= price or (progress and ours >= theirs + 3 and price == gain + 1)

def _funding_counter(view, give, take, plans, rivals, builds, weights):
    mine, market = view["mine"], view["market"]
    if _count(give) > _count(take) or view["totals"][view["active"]] < 1:
        return None
    after = _after(mine, take, give)
    if any([missing and not any(_deficit(after, cost)) for _, cost, _, missing in plans]):
        return None
    # A concrete reply may propose any enabled kind. Offer the agreed
    # payment kind when one different card would now fund development.
    for _, cost, want, missing in sorted(plans, reverse=True):
        if missing != 1:
            continue
        i = _first_kind(want)
        if i not in market["kinds"]:
            continue
        for j in market["kinds"]:
            if take[j] and mine[j] > cost[j] and i != j:
                get, pay = _lot(i, 1), _lot(j, 1)
                if _safe_reply(view, get, pay, plans, rivals, builds, weights):
                    return [get, pay]
    return None

def _respond_public(view, offer, plans, rivals, builds):
    mine, seat, market = view["mine"], view["seat"], view["market"]
    if _winning(view, view["active"]):
        return ["pass", market["rev"], seat]
    give, take = offer["give"], offer["take"]
    weights = _resource_weights(view)
    if "flex" not in offer and _safe_reply(view, give, take, plans, rivals, builds, weights):
        counter = _funding_counter(view, give, take, plans, rivals, builds, weights)
        if counter != None:
            give, take = counter
        return ["reply", market["rev"], seat, give, take]
    legacy = _respond(mine, seat, market, offer)
    if legacy[0] == "reply" and _safe_reply(view, legacy[3], legacy[4], plans, rivals, builds, weights):
        return legacy
    if "flex" not in offer:
        # Try another one-card counter if the first kind is reserved.
        for i in market["kinds"]:
            if give[i]:
                for j in market["kinds"]:
                    if take[j] and mine[j]:
                        get, pay = _lot(i, 1), _lot(j, 1)
                        if _safe_reply(view, get, pay, plans, rivals, builds, weights):
                            return ["reply", market["rev"], seat, get, pay]
    return ["pass", market["rev"], seat]

def _resolve_public(view, offer, plans, rivals, builds):
    mine, market = view["mine"], view["market"]
    answers, peers = offer["replies"], offer["peers"]
    if any([str(peer) not in answers for peer in peers]):
        return None
    best, winner = None, None
    targets = []
    for value, cost, want, wanted in plans:
        if wanted in (1, 2, 3) and all([want[i] <= offer["take"][i] for i in CARDS]):
            bank, _ = _bank_plan(market, _surplus(mine, cost, market["kinds"]), want, wanted)
            targets.append((value, cost, want, wanted, bank))
    if not targets:
        return _resolve(mine, market, offer, view, rivals, builds)
    wins = _sole_win(view)
    weights = _resource_weights(view)
    ours = _count(mine)
    for peer in peers:
        reply = answers[str(peer)]
        if reply == None:
            continue
        give, take = reply
        if not _valid_terms(give, take, market["kinds"]) or any([take[i] < n for i, n in enumerate(offer["take"])]):
            continue
        price, gain = _count(give), _count(take)
        theirs = view["totals"][peer]
        if gain > theirs or (price > gain + 1 and not wins):
            continue
        if _avoid_partner(view, peer, give, take, builds, wins):
            continue
        after = _after(mine, give, take)
        if after == None:
            continue
        for value, cost, want, wanted, bank in targets:
            if price > _price_ceiling(view, wanted, gain, ours, theirs, wins):
                continue
            if (bank and price >= bank) or any(_deficit(after, cost)):
                continue
            spare = [max(0, n - cost[i]) for i, n in enumerate(mine)]
            if not wins and price > _opening_price(wanted) and not _worth_paying(give, take, spare, weights):
                continue
            risk = _discard_risk(view, peer, theirs, theirs - gain + price)
            key = (-_leader_risk(view, peer), value, -price, peer not in rivals, -_seat_value(view, "scores", peer), -risk, gain, -peer)
            if best == None or key > best:
                best, winner = key, peer
    if winner != None and not wins and _leader_risk(view, winner):
        retry = _propose_public(view, plans, rivals, builds)
        if retry != None and retry[0] == "offer" and not _leader_risk(view, retry[4][0]):
            winner = None
    return ["cancel", market["rev"]] if winner == None else ["accept", market["rev"], winner]

def trade(view, level, risk, aggression):
    seat, market = view["seat"], view["market"]
    offer = market["offer"]
    if "board" in view and "cost" in view and "totals" in view and not view["board"]["opening"]:
        if seat == view["active"]:
            if offer != None:
                return _resolve_public(view, offer, *_plans(view))
            if view["partners"] and not any([m[0] in BUILD_NOW for m in view["menu"]]):
                return _propose_public(view, *_plans(view))
        elif offer != None and seat in offer["peers"] and str(seat) not in offer["replies"]:
            return _respond_public(view, offer, *_plans(view))
    if seat == view["active"]:
        if offer == None:
            return _propose(view)
        return _resolve(view["mine"], market, offer)
    if offer != None and seat in offer["peers"] and str(seat) not in offer["replies"]:
        return _respond(view["mine"], seat, market, offer)
    return None
