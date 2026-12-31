# specscore:implements feature/scout#req:choose
def score(kind, level, risk, aggression):
    return _scores(level, risk, aggression)[kind]


def _scores(level, risk, aggression):
    return {
        "wait": 1, "timber": 9, "wall": 9, "discard": 1, "trade": 0, "remove": 0, "progress-barter": 0, "road": 5 + 2 * risk,
        "farm": 10, "improve": 10, "settle": 11, "city": 8 + 2 * level, "metropolis": 9 + 2 * level,
        "recruit": 3 + 2 * aggression, "promote": 4 + 2 * aggression, "activate": 4 + 2 * aggression,
        "progress-play": 8, "development-play": 8, "development-buy": 6,
        "move": 1, "displace": 1, "chase": 12, "attack": 9 + 4 * aggression,
        "capture": 6 + 3 * aggression, "defeat": 5 + 3 * aggression,
    }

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

def _knights(board):
    return board.get("progress", {}).get("knights", board.get("knights", []))

# A knight has to leave its corner before its owner can settle there. Where
# homes take garrisons, one knight can stay.
def _open_to_owner(board, v):
    knights = _knights(board)
    return not board["sites"][v][0] or bool(board.get("garrisons") and knights and len(knights[v]) == 1)

# A classic game has five settlements and four cities per seat. An upgrade
# returns the settlement. A pillaged city stays a city piece while no settlement
# piece is left for it. Its owner has to raise it before any other upgrade.
def _pieces(board, seat):
    if not board.get("classic"):
        return [9, 9]
    cache = board.get("routeCache", {})
    if "pieces" not in cache:
        left, fallen = {}, board.get("lostCities", [])
        for v, owner, home in _homes(board):
            left.setdefault(owner, [5, 4])[int(home > 1 or v in fallen)] -= 1
        cache["pieces"] = left
    return cache["pieces"].get(seat, [5, 4])

# Most corners are empty. Look for the homes once per decision.
def _homes(board):
    cache = board.get("routeCache", {})
    if "homes" not in cache:
        cache["homes"] = [(v, site[0], site[1]) for v, site in enumerate(board["sites"]) if site[1]]
    return cache["homes"]

def _map(board):
    cache = board.get("routeCache", {})
    if "roadMap" in cache:
        return cache["roadMap"]
    sites, income, player = board["sites"], board["income"], board["player"]
    kinds, rolls = _coverage(board)
    blocked = {v:True for v, site in enumerate(sites) if site[0] or site[1]}
    network = {v:True for v in blocked if sites[v][0] == player}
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
    # Standard allows a settlement on an owned road end with no nearby
    # home, unless our own knight has to leave first. Save its wood and brick.
    reached = {v:True for v in network if income[v] and sites[v][0] in (0, player) and v not in adjacent and
               _open_to_owner(board, v)}
    # Do not plan a mutually exclusive settlement next door to one we
    # already reached. It remains legal to pass through that corner.
    if reached:
        for a, b in board["edges"]:
            if a in reached:
                blocked[b] = True
            if b in reached:
                blocked[a] = True
    if not _pieces(board, player)[0]:
        # No road leads to a settlement that we cannot place.
        reached, blocked = {}, {v:True for v in range(len(sites))}
    values = {v:_value(xs, kinds, rolls, False) for v, xs in enumerate(income) if xs and v not in blocked and v not in network}
    targets = [values.get(v, 0) for v in range(len(sites))]
    result = network, outward, values, targets, kinds, rolls, reached
    cache["roadMap"] = result
    return result


def _settlement_rank(board, v, kinds, rolls, values):
    if v not in values:
        values[v] = _value(board["income"][v], kinds, rolls, False)
    return values[v]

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

# A recruit stays on its corner, so keep it off our next building sites. Where
# homes take garrisons it can stay there when we settle. Prefer a corner that
# rivals need as well, and with garrisons the door of a home with room.
def _recruit_rank(board, v, reached):
    if v in reached and not board.get("garrisons"):
        return -1000
    p, sites = board["player"], board["sites"]
    rivals = {owner:True for a, b, owner in board["roads"] if owner != p and v in (a, b)}
    rank = 1 + 2 * len(rivals)
    if board.get("classic") and _threatened(board, rivals):
        # A new knight there would only be displaced.
        rank = 0
    if board.get("garrisons"):
        rank += int(any([_has_room(board, b if a == v else a) for a, b in board["edges"] if v in (a, b)]))
    return rank

# In a classic game a stronger ready knight can push ours off its corner.
def _threatened(board, rivals):
    cache = board.get("routeCache", {})
    if "stronger" not in cache:
        sites = board["sites"]
        cache["stronger"] = {sites[v][0]: True for v, army in enumerate(_knights(board)) if army and not sites[v][1] and
                             any([unit[1] > 1 and unit[2] for unit in army if len(unit) > 2])}
    return any([seat in cache["stronger"] for seat in rivals])

# Displace a knight that has no corner to go to: its owner loses it. Ours has to
# be readied again, so keep it while the barbarians are near.
def _sends_home(board, move):
    src, dst = move[1:3]
    if board.get("progress", {}).get("barbarians", 0) >= 4:
        return False
    owner = board["sites"][dst][0]
    return not _relocation_targets(board, owner, dst) and not any(
        [seat == owner and src in (a, b) for a, b, seat in board["roads"]])

def _has_room(board, v):
    owner, home = board["sites"][v]
    knights = _knights(board)
    return owner == board["player"] and home > 0 and len(knights[v] if knights else []) < home

# A knight inside a home is ready without grain and guards it. Move the
# strongest knight that still needs grain.
def _shelter_rank(board, move):
    a, b, kid = move[1:4]
    if not board.get("garrisons") or board["sites"][a][1] or not board["sites"][b][1]:
        return 0
    knights = _knights(board)
    entering = [unit for unit in knights[a] if kid in (0, unit[0])] if knights else []
    return _count([2 * unit[1] - int(unit[2]) if len(unit) > 2 else 2 * unit[1] for unit in entering])

# Chase the robber off a tile that should pay us. It costs the knight's
# readiness, so leave it alone on every other tile.
def _robber_costs_us(board):
    facts = board.get("progress", {})
    robber, tiles = facts.get("robber", -1), facts.get("tiles", [])
    if robber < 0 or robber >= len(tiles) or facts["terrain"][robber][0] < 0:
        return False
    return any([board["sites"][v][0] == board["player"] and board["sites"][v][1] > 0 for v in tiles[robber]])

def _rank(menu, board):
    network, outward, values, targets, covered_kinds, covered_rolls, reached = _map(board)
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
            if k == "settle":
                value = _settlement_rank(board, v, covered_kinds, covered_rolls, values)
            else:
                kinds, rolls = covered_kinds, covered_rolls
                if not board["opening"]:
                    # Compare the upgrade to the rest of the portfolio.
                    kinds, rolls = {}, {}
                    for i, site in enumerate(board["sites"]):
                        if i != v and site[0] == board["player"] and site[1]:
                            for resource, roll, _ in board["income"][i]:
                                kinds[resource], rolls[roll] = True, True
                value = _value(board["income"][v], kinds, rolls, True)
            if board["opening"]:
                # Placing here blocks this corner and its immediate neighbours.
                # Prefer sites with a viable exit for the mandatory free road.
                exits = [targets[w] for u in outward[v] for w in outward[u] if w != v and w not in outward[v]]
                if exits and max(exits):
                    value += 100 + max(exits) // 6
            ranks.append(value)
        elif k == "recruit":
            ranks.append(_recruit_rank(board, move[1], reached))
        elif k == "move":
            ranks.append(_shelter_rank(board, move))
        else:
            ranks.append(0)
    return ranks

def _seat_value(view, key, seat):
    values = view.get(key, [])
    return values[seat] if seat < len(values) else 0

def _winning(view, seat):
    goal = view.get("goal", 0)
    return goal > 0 and _seat_value(view, "scores", seat) + 1 >= goal

def _classic(view):
    return view.get("classic", False) or view.get("board", {}).get("classic", False)

def _sole_win(view):
    seat = view["seat"]
    if _classic(view):
        # Only the player on turn wins, whatever the others have.
        return _winning(view, seat)
    score_after = _seat_value(view, "scores", seat) + 1
    return (_winning(view, seat) and
            all([n < score_after for i, n in enumerate(view.get("scores", [])) if i != seat]))

def _build_sites(board):
    cache = board.get("routeCache", {})
    if "buildSites" in cache:
        return cache["buildSites"]
    player, sites = board["player"], board["sites"]
    n = len(sites)
    blocked = [site[1] for site in sites]
    for edge in board["edges"]:
        a = edge[0]
        b = edge[1]
        if sites[a][1] or sites[b][1]:
            blocked[a] = True
            blocked[b] = True

    # Assign one bit per road owner, independent of seat numbers. An army
    # can leave the site open for its owner only. Buildings block all seats.
    # A seat without a settlement piece claims nothing.
    bits, flags, legal = {}, {}, {}
    for road in board["roads"]:
        seat = road[2]
        if seat not in bits:
            bits[seat] = 1 << len(bits)
            flags[seat] = bits[seat] if _pieces(board, seat)[0] else 0
        flag = flags[seat]
        for v in road[:2]:
            if not blocked[v] and (not sites[v][0] or sites[v][0] == seat and _open_to_owner(board, v)):
                legal[v] = legal.get(v, 0) | flag

    # Rival claims at this site or one edge away can deny a settlement.
    # Always read from legal so claims never propagate a second hop.
    mine = flags.get(player, 0)
    villages = sorted([v for v, claims in legal.items() if claims & mine])
    nearby = {v:legal[v] for v in villages}
    if villages:
        for edge in board["edges"]:
            a = edge[0]
            b = edge[1]
            if a in nearby:
                nearby[a] |= legal.get(b, 0)
            if b in nearby:
                nearby[b] |= legal.get(a, 0)
    rivals = {v:{seat: True for seat in bits if seat != player and nearby[v] & bits[seat]} for v in villages}
    upgrades, builds = {"city": [], "metropolis": []}, {}
    # Nobody buys a metropolis in a classic game.
    expansion = board.get("mode") == "expansion" and not board.get("classic")
    metropolis_unlocked = board.get("metropolisUnlocked", False)
    lost = board.get("lostCities", [])
    raising = {sites[v][0]: True for v in lost}
    for v, owner, home in _homes(board):
        if home == 1 and (v in lost if owner in raising else _pieces(board, owner)[1]):
            builds.setdefault(owner, {})["city"] = True
            if owner == player:
                upgrades["city"].append(v)
        elif expansion and home == 2 and (owner != player or metropolis_unlocked):
            builds.setdefault(owner, {})["metropolis"] = True
            if owner == player:
                upgrades["metropolis"].append(v)
    settlers = 0
    for claims in legal.values():
        settlers |= claims
    for seat in bits:
        if settlers & bits[seat]:
            builds.setdefault(seat, {})["settle"] = True
    result = villages, upgrades, rivals, builds
    cache["buildSites"] = result
    return result

def _coverage(board):
    cache = board.get("routeCache", {})
    if "coverage" in cache:
        return cache["coverage"]
    kinds, rolls = {}, {}
    for v, owner, _ in _homes(board):
        if owner == board["player"]:
            for kind, roll, _ in board["income"][v]:
                kinds[kind], rolls[roll] = True, True
    cache["coverage"] = (kinds, rolls)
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

# specscore:implements feature/scout#req:routes
# Only networks incident to the changed edges or corners can change length.
# The host exposes the same pure scorer used to award the public title.
def _route_context(board):
    if "route" not in board or "routeLength" not in board or board["opening"]:
        return None
    cache = board.get("routeCache", {})
    if "ends" not in cache:
        ends = [{} for _ in board["sites"]]
        by_seat = [[] for _ in board["route"]["lengths"]]
        junctions, p = {}, board["player"]
        for a, b, owner in board["roads"]:
            by_seat[owner].append((a, b))
            for v in (a, b):
                degree = ends[v].get(owner, 0) + 1
                ends[v][owner] = degree
                if degree == 2 and owner != p:
                    junctions[v] = True
        cache.update({"ends":ends, "roadsBySeat":by_seat, "roadGraphs":{}, "baseSections":{}, "lengths":{},
                      "groups":{}, "routeWork":26000 if board.get("classic") else 52000, "rivalJunctions":junctions, "ordinarySites":{}})
    return cache

def _route_holder(lengths, incumbent, minimum):
    high = max(lengths)
    if high < minimum:
        return 0
    leaders = [seat for seat in range(1, len(lengths)) if lengths[seat] == high]
    return incumbent if incumbent in leaders else leaders[0] if len(leaders) == 1 else 0

def _projected_winner(board, scores):
    goal = board.get("goal", 0)
    if goal and _classic(board):
        # We win on our turn. A rival that gains the last point wins on its own.
        p, before = board["player"], board["scores"]
        if scores[p] >= goal:
            return p
        return max([0] + [seat for seat, n in enumerate(scores) if n >= goal and n > before[seat]])
    high = max(scores)
    if not goal or high < goal:
        return 0
    leaders = [seat for seat in range(1, len(scores)) if scores[seat] == high]
    return leaders[0] if len(leaders) == 1 else 0

def _walk_road_sections(own, links, candidates, sites, seat, removed):
    seen, sections = {removed:True}, []
    for index in candidates:
        if index in seen:
            continue
        queue, corners, forks = [index], {}, 0
        seen[index] = True
        for i in range(len(own)):
            if i >= len(queue):
                break
            for v in own[queue[i]]:
                if v in corners or sites[v][0] not in (0, seat):
                    continue
                corners[v] = True
                incident = links[v]
                forks += max(0, len(incident) - int(removed in incident) - 2)
                for road in incident:
                    if road not in seen:
                        seen[road] = True
                        queue.append(road)
        sections.append({"edges":queue, "corners":corners, "size":len(queue), "forks":forks, "extra":(), "length":None})
    return sections


def _road_sections(board, context, sites, seat, changed=(), skip=()):
    own = context["roadsBySeat"][seat]
    graphs, base = context["roadGraphs"], context["baseSections"]
    if seat not in graphs:
        links, indices = {}, {}
        for i, edge in enumerate(own):
            indices[edge] = i
            for v in edge:
                links.setdefault(v, []).append(i)
        graphs[seat] = (links, indices)
    links, indices = graphs[seat]
    if seat not in base:
        sections = _walk_road_sections(own, links, range(len(own)), board["sites"], seat, -1)
        by_edge = {i:group for group, section in enumerate(sections) for i in section["edges"]}
        base[seat] = (sections, by_edge)
    sections, by_edge = base[seat]
    removed = indices.get(skip, -1)
    affected = {by_edge[i]:True for v in changed for i in links.get(v, ())}
    if removed >= 0:
        affected[by_edge[removed]] = True
    if not affected:
        return sections
    # A new blocker can split a section; lifting one can join all sections
    # incident to that corner. The other sections retain their exact scores.
    candidates, kept = [], []
    for group, section in enumerate(sections):
        if group in affected:
            candidates.extend(section["edges"])
        else:
            kept.append(section)
    return kept + _walk_road_sections(own, links, candidates, sites, seat, removed)


def _own_road_groups(board, context, skip):
    groups = context["groups"]
    if skip not in groups:
        sections = _road_sections(board, context, board["sites"], board["player"], skip=skip)
        by_vertex = {v:group for group, section in enumerate(sections) for v in section["corners"]}
        groups[skip] = (by_vertex, sections)
    return groups[skip]


def _route_capacity(board, context, a, b, skip=()):
    # Any newly longer trail must use the added edge. Its size is bounded by
    # the distinct road groups at the two ends of that edge plus the new edge.
    by_vertex, sections = _own_road_groups(board, context, skip)
    group_a, group_b = by_vertex.get(a, -1), by_vertex.get(b, -1)
    return 1 + (sections[group_a]["size"] if group_a >= 0 else 0) + (sections[group_b]["size"] if group_b >= 0 and group_b != group_a else 0)


def _added_road_sections(board, context, seat, added, removed):
    by_vertex, sections = _own_road_groups(board, context, removed)
    join = {by_vertex[v]:True for v in added if v in by_vertex}
    forks = len([v for v in added if v in by_vertex and context["ends"][v][seat] - int(v in removed) >= 2])
    edges, kept = [], []
    for group, section in enumerate(sections):
        if group in join:
            edges.extend(section["edges"])
            forks += section["forks"]
        else:
            kept.append(section)
    kept.append({"edges":edges, "size":len(edges) + 1, "forks":forks, "extra":added, "length":None})
    return kept


def _section_length(board, context, sites, seat, section):
    if not section["forks"]:
        # A connected road section without a fork is a path or a cycle.
        return section["size"]
    if section["length"] == None:
        own = context["roadsBySeat"][seat]
        roads = [[own[i][0], own[i][1], seat] for i in section["edges"]]
        if section["extra"]:
            a, b = section["extra"]
            roads.append([a, b, seat])
        section["length"] = board["routeLength"](roads, sites, seat)
    return section["length"]


def _trial_length(board, context, sites, seat, added, removed, changed):
    if added:
        # Adding our road joins only the sections at its unblocked endpoints.
        sections = _added_road_sections(board, context, seat, added, removed)
    else:
        sections = _road_sections(board, context, sites, seat, changed, removed)
    if not any([section["forks"] for section in sections]):
        return max([0] + [section["size"] for section in sections])
    # Keep the same conservative allowance for all projected branches, even
    # when an unchanged section's exact score is already in the board cache.
    cost = _count([100 * section["size"] * section["size"] * (1 << min(section["forks"], 12)) for section in sections])
    if cost > context["routeWork"]:
        return -1
    context["routeWork"] -= cost
    return max([0] + [_section_length(board, context, sites, seat, section) for section in sections])


def _route_outcome(board, ends, claim=None, vacate=-1, add=None, remove=None):
    # Result: [new holder, own length delta, biggest enemy cut, danger, win].
    if ends == None:
        return (0, 0, 0, False, False)
    route, p = board["route"], board["player"]
    holder, lengths = route["holder"], route["lengths"]
    affected = {}
    degrees = ends["ends"]
    if claim != None and board["sites"][claim[0]][0] != claim[1]:
        for seat, degree in degrees[claim[0]].items():
            if degree >= 2 and seat != claim[1]:
                affected[seat] = True
    if vacate >= 0:
        for seat, degree in degrees[vacate].items():
            if degree >= 2 and seat != board["sites"][vacate][0]:
                affected[seat] = True
    if remove != None and (lengths[remove[2]] >= route["minimum"] or remove[2] == p and lengths[p] >= 3):
        affected[remove[2]] = True
    if add != None:
        seat = add[2]
        highest = max(lengths)
        road_count = len(ends["roadsBySeat"][seat])
        enough_roads = road_count + int(remove == None or remove[2] != seat) >= route["minimum"] - 1
        needs_growth = seat != holder and (lengths[seat] < route["minimum"] or road_count + 1 >= highest)
        if enough_roads and needs_growth:
            skip = tuple(remove[:2]) if remove != None and remove[2] == seat else ()
            capacity = _route_capacity(board, ends, add[0], add[1], skip)
            if capacity > lengths[seat] and capacity >= route["minimum"] - 1:
                affected[seat] = True
    if not affected:
        return (holder, 0, 0, False, False)
    after, cache = list(lengths), ends["lengths"]
    for seat in affected:
        block = claim[0] if claim != None and claim[1] != seat and board["sites"][claim[0]][0] in (0, seat) and degrees[claim[0]].get(seat, 0) >= 2 else -1
        free = vacate if vacate >= 0 and board["sites"][vacate][0] != seat and degrees[vacate].get(seat, 0) >= 2 else -1
        added = tuple(add[:2]) if add != None and add[2] == seat else ()
        removed = tuple(remove[:2]) if remove != None and remove[2] == seat else ()
        key = (seat, block, free, added, removed)
        if key not in cache:
            sites = board["sites"]
            if block >= 0 or free >= 0:
                sites = list(sites)
                if free >= 0:
                    sites[free] = (0, 0)
                if block >= 0:
                    sites[block] = (claim[1], 0)
            cache[key] = _trial_length(board, ends, sites, seat, added, removed, (block, free))
        if cache[key] < 0:
            # Adding only our road cannot benefit a rival. For an unresolved
            # cut or relocation, withhold optional play rather than risk a loss.
            risky = remove != None or claim != None or vacate >= 0
            return (holder, 0, 0, risky, False)
        after[seat] = cache[key]
    new = _route_holder(after, holder, route["minimum"])
    scores = list(board.get("scores", []))
    won = 0
    if scores and new != holder:
        if holder:
            scores[holder] -= route["points"]
        if new:
            scores[new] += route["points"]
        won = _projected_winner(board, scores)
    cut = max([0] + [lengths[i] - after[i] for i in affected if i != p and lengths[i] >= route["minimum"]])
    danger = (holder == p and new != p) or won not in (0, p)
    return (new, after[p] - lengths[p], cut, danger, won == p)

def _route_priority(board, outcome, build=False):
    new, growth, cut, danger, win = outcome
    p, holder = board["player"], board["route"]["holder"]
    if danger:
        return -1
    if build and new != holder:
        scores = list(board["scores"])
        points = board["route"]["points"]
        if holder:
            scores[holder] -= points
        if new:
            scores[new] += points
        scores[p] += 1
        win = _projected_winner(board, scores) == p
    if win:
        return 100
    if new == p and new != holder:
        return 28 + max(growth, cut)
    if holder not in (0, p) and new != holder:
        return (25 if new == 0 else 17) + cut
    if cut:
        return 11 + cut
    length = board["route"]["lengths"][p]
    return 10 + growth if growth > 0 and length + growth >= board["route"]["minimum"] - 1 else 0

def _knight_vacates(board, v):
    knights = _knights(board)
    return not board["sites"][v][1] and (not knights or len(knights[v]) == 1)

_ORDINARY_ROUTE_MOVES = ("road", "recruit", "settle", "move", "displace")
_PENDING_ROUTE_MOVES = ("progress-build", "progress-remove", "progress-displace", "progress-retreat",
                        "progress-seat", "progress-knight", "progress-replace")
_BUILDINGS = ("settle", "city", "metropolis")


def _ordinary_route(board, ends, move):
    kind, p = move[0], board["player"]
    if kind == "road":
        return _route_priority(board, _route_outcome(board, ends, add=[move[1], move[2], p]))
    junctions = ends["rivalJunctions"]
    if kind in ("move", "displace"):
        src, dst = move[1], move[2]
        vacate = src if src in junctions and _knight_vacates(board, src) else -1
    else:
        dst, vacate = move[1], -1
    target = dst if dst in junctions and board["sites"][dst][0] != p else -1
    # A knight can affect a rival trail only at a junction of that rival's roads.
    if target < 0 and vacate < 0:
        return 0
    build = kind == "settle"
    key = (target, vacate, build)
    results = ends["ordinarySites"]
    if key not in results:
        claim = (target, p) if target >= 0 else None
        outcome = _route_outcome(board, ends, claim=claim, vacate=vacate)
        # Do not walk away from a junction and give a rival the title, not even
        # to cut another one: the next turn would undo it, and so on.
        opens = vacate >= 0 and outcome[0] not in (0, p, board["route"]["holder"])
        results[key] = -1 if opens else _route_priority(board, outcome, build)
    return results[key]


def choose(menu, level, risk, aggression, pending=False, board=None):
    if type(pending) != "bool":
        fail("invalid pending status")
    if not menu:
        fail("empty menu")
    if pending and board == None:
        return 0
    kinds = {move[0]:True for move in menu}
    progress = board.get("progress") if board != None else None
    route_moves = _PENDING_ROUTE_MOVES if pending else _ORDINARY_ROUTE_MOVES + ("progress-play",)
    ends = _route_context(board) if board != None and any([kind in kinds for kind in route_moves]) else None
    if pending:
        if progress != None and progress.get("phase"):
            return _progress_choice(menu, board, ends, risk)
        if board != None and "progress-build" in kinds:
            ranks = _rank(menu, board)
            if ends != None:
                ranks = [_free_road_value(board, ends, m, n) for m, n in zip(menu, ranks)]
            return ranks.index(max(ranks))
        return 0
    scores = _scores(level, risk, aggression)
    for kind in kinds:
        scores[kind]  # Reject every unknown ordinary action, including after a winning choice.
    placed = board != None and not board["opening"] and "cost" in board
    tactical, buildings = {}, {}
    if ends != None or placed:
        for i, move in enumerate(menu):
            kind = move[0]
            tactic = _ordinary_route(board, ends, move) if ends != None and kind in _ORDINARY_ROUTE_MOVES else 0
            if tactic == 100:
                return i
            if tactic:
                tactical[i] = tactic
            if placed and tactic >= 0 and kind in _BUILDINGS:
                buildings[kind] = True
    compare = "settle" in buildings and "city" in buildings
    if buildings and _winning(board, board["player"]):
        candidates = [m for i, m in enumerate(menu) if tactical.get(i, 0) >= 0]
        index = _compare_builds(candidates, board) if compare else _first_build(candidates)
        return menu.index(candidates[index])
    classic = placed and board.get("classic", False)
    if classic:
        claim = _claim_choice(menu, board)
        if claim >= 0 and _seat_value(board, "scores", board["player"]) + 2 >= board.get("goal", 0):
            return claim
    preferred = _compare_builds(menu, board) if compare else -1
    ranks = _rank(menu, board) if board != None and any([kind in kinds for kind in _BUILDINGS + ("road","recruit","move")]) else None
    context = _progress_context(board) if progress != None and "progress-play" in kinds else None
    best, choice = (-1, 0), 0
    for i, move in enumerate(menu):
        kind = move[0]
        rank = ranks[i] if ranks != None else 0
        tactic = tactical.get(i, 0)
        if tactic < 0 or (kind == "road" and ranks != None and not rank and not tactic):
            continue
        points = scores[kind]
        if classic:
            if len(move) == 4 and kind == "improve":
                if i != claim:
                    continue
                points = 27
            elif kind == "progress-barter" and _barter_benefit(board, _progress_context(board)) > 0:
                points = scores["progress-play"]
            elif kind == "displace" and not tactic and _sends_home(board, move):
                points = scores["activate"] + 1
            elif kind == "discard":
                rank = -_give_value(board, _progress_context(board), move[1])
        if kind == "recruit" and rank < 0 and not tactic:
            continue
        if kind == "chase" and board != None and not _robber_costs_us(board):
            continue
        if kind == "move" and rank > 0:
            points = scores["activate"] + 1
        if preferred >= 0 and kind in ("settle", "city") and not tactic:
            if i != preferred and tactical.get(preferred, 0) >= 0:
                continue
            points = max(scores["city"], scores["settle"])
        if context != None and kind == "progress-play":
            points, rank = _cached_progress_play(move[1], board, context, ends, risk)
            if points < 0:
                continue
        key = (max(points, tactic), rank)
        if key > best:
            best, choice = key, i
    return choice

# A metropolis is worth two points, like the Longest Route, and nobody can
# pillage its city. Put it on our most productive one.
def _claim_choice(menu, board):
    best, choice = -1, -1
    for i, move in enumerate(menu):
        if move[0] == "improve" and len(move) == 4:
            value = _value(board["income"][move[3]], {}, {}, True)
            if value > best:
                best, choice = value, i
    return choice

def _points_rate(points, wait):
    return 48 * points // (4 + wait)

# Prefer the plan that earns most points per round, counting one round for the
# time to use it. Equal plans keep the order of their sites. Points are fifths:
# a metropolis brings ten. A development card is worth about two: one in five is
# a point, half are patrols for the army. So is a card chance of a track.
def _by_forecast(view, builds, sites):
    board, costs, mine = view["board"], view["cost"], view["mine"]
    gain, rates = _rates(view), _bank_rates(board)
    choices = [(5, value, cost, cost) for value, cost, _, _ in builds]
    choices += [(points, 0, cost, cost) for points, cost in _improvements(board)]
    if board.get("deck"):
        card = [0, 1, 0, 0, 1, 1, 0, 0, 0]
        choices.append((2, 0, card, card))
    if not sites and view.get("active") in (None, board["player"]) and _pieces(board, board["player"])[0] and "settle" in costs:
        # On our own turn, pay for the first road now, but count the whole way to the settlement.
        roads = _roads_to_site(board)
        if roads:
            road, settle = [costs[kind] + [0] * (len(CARDS) - len(costs[kind])) for kind in ("road", "settle")]
            choices.append((5, 0, road, [n + roads * road[i] for i, n in enumerate(settle)]))
    # The hand and the income stay the same during one decision.
    waits, result = board.get("routeCache", {}).setdefault("waits", {}), []
    for points, value, cost, whole in choices:
        key = tuple(whole)
        if key not in waits:
            waits[key] = _wait_for(whole, mine, gain, rates)
        soon = _points_rate(points, waits[key])
        want = _deficit(mine, cost)
        result.append((1000 * soon + value, cost, want, _count(want)))
    return result

# Expected cards per round in 1/36, one round being a roll of every player.
# The host can switch the bonus cards of the roller on.
def _rates(view):
    board = view["board"]
    cache = board.get("routeCache", {})
    if "gain" in cache:
        return cache["gain"]
    p = board["player"]
    seats = max(1, len([n for n in view.get("scores", []) if n]))
    gain, commodity = [0] * len(CARDS), {0:6, 1:7, 5:8}
    expansion = board.get("mode") == "expansion"
    for v, owner, home in _homes(board):
        if owner == p:
            for kind, roll, guild in board["income"][v]:
                ways = seats * min(roll - 1, 13 - roll)
                gain[kind] += ways
                if home > 1:
                    gain[commodity[kind] if guild and expansion else kind] += ways
    if board.get("bonusCards"):
        gain[0] += 54
        gain[1] += 54
    cache["gain"] = gain
    return gain

# Quarters of a round until income and the bank pay for a build. Fractions of
# a card count, so this compares plans rather than predicting a turn.
def _wait_for(cost, mine, gain, rates):
    kinds = [(144 * (n - cost[i]), gain[i], rates[i]) for i, n in enumerate(mine) if n or cost[i] or gain[i]]
    t = 0
    for _ in range(64):
        need, speed = 0, 1
        for left, more, rate in kinds:
            left += t * more
            if left < 0:
                need -= left
                speed += more
            elif rate:
                need -= left // rate
                speed += more // rate + 1
        if need <= 0:
            return t
        # What is short shrinks ever more slowly, so this step never goes too
        # far. The margin covers the rounding of the bank.
        t += max(1, (need - len(kinds)) // speed)
        if t >= 64:
            return 64
    return 64

def _bank_rates(board):
    rates = board.get("progress", {}).get("rates") or [4, 4, 4, 0, 4, 4]
    return rates + [0] * (len(CARDS) - len(rates))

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

# A classic game shows how many cards of each kind the bank can still sell, up
# to three. Without that fact the bank never runs out.
def _in_supply(market, kind, n):
    supply = market.get("supply")
    return n if supply == None else min(n, supply[kind])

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
    if rate in (2, 3, 4) and spare >= rate and _in_supply(market, want, 1):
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

# The next improvement of each track. It wins a metropolis at level four on a
# free track, or at level five while the holder has only four. Both levels need
# a city without a metropolis, except for the holder.
def _improvements(board):
    facts, p, sites = board.get("progress", {}), board["player"], board["sites"]
    if "metropolises" not in facts or not _has_city(board):
        return []
    free = any([owner == p and home == 2 for _, owner, home in _homes(board)])
    plans, levels = [], facts["levels"]
    for track, site in enumerate(facts["metropolises"]):
        level = levels[p][track]
        holder = sites[site][0] if site >= 0 else 0
        if level < 5 and (level < 3 or free or holder == p):
            claims = (level == 3 and not holder) or (level == 4 and holder != p and levels[holder][track] == 4)
            plans.append((10 if claims else 2, _lot(6 + track, facts["improvePrices"][track])))
    return plans

def _has_city(board):
    return any([owner == board["player"] and home >= 2 for _, owner, home in _homes(board)])

def _roads_to_site(board):
    network, outward, _, targets, _, _, _ = _map(board)
    seen, edge = {}, list(network)
    for roads in range(1, 1 + min(3, board["stock"])):
        reach = []
        for v in edge:
            for w in outward[v]:
                if w not in seen:
                    seen[w] = True
                    reach.append(w)
        if any([targets[w] for w in reach]):
            return roads
        edge = reach
    return 0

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
    if _classic(view):
        plans = _by_forecast(view, plans, sites)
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
    cache = view.get("board", {}).get("routeCache", {})
    key = ("risk", peer)
    if key not in cache:
        cache[key] = _rate_leader(view, peer)
    return cache[key]

def _rate_leader(view, peer):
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

# In a classic game commodities buy nothing but improvements, so what the next
# level does not need can pay the bank and other players.
def _spare(view, cost):
    mine, kinds, board = view["mine"], view["market"]["kinds"], view["board"]
    spare, facts = _surplus(mine, cost, kinds), board.get("progress", {})
    if "metropolises" in facts:
        city = _has_city(board)
        for track, price in enumerate(facts["improvePrices"]):
            spare[6 + track] = max(0, mine[6 + track] - max(cost[6 + track], price if city else 0))
    return spare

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
    sold = [_in_supply(market, i, n) for i, n in enumerate(want)]
    if not any(sold):
        return 0, None
    whole = sold == want
    sources = sorted([(rate, i) for i, rate in enumerate(rates) if rate in (2, 3, 4) and spare[i] >= rate])
    price, first = 0, None
    for rate, i in sources:
        bought = min(wanted, spare[i] // rate)
        if bought:
            if first == None:
                j = _first_kind(sold)
                n = min(bought, sold[j])
                first = ["bank", market["rev"], _lot(i, rate * n), _lot(j, n)]
            price += rate * bought
            wanted -= bought
    return (price if whole and wanted == 0 else 0), first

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
    candidates = [p for p in plans if p[3] in (1, 2, 3) and (_classic(view) or not any(p[2][len(TARGET):]))]
    if _classic(view):
        # The other plans are clearly slower or worth less.
        # After a long look at the routes, only the best one gets an offer.
        long = view["board"].get("routeCache", {}).get("routeWork", 26000) < 13000
        candidates = sorted(candidates, reverse=True)[:1 if long else 3]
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
        spare = _spare(view, cost)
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
            bank, _ = _bank_plan(market, _spare(view, cost), want, wanted)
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

# Others can propose terms to the player on turn. Judge each proposal like an
# answer to an offer of its own, accept the cheapest good one or decline all.
def _judge_proposals(view, offer, plans, rivals, builds):
    best, choice = None, ["cancel", view["market"]["rev"]]
    for peer in offer["peers"]:
        give, take = offer["replies"][str(peer)]
        alone = dict(offer, give=give, take=take, peers=[peer], replies={str(peer): [give, take]})
        answer = _resolve_public(view, alone, plans, rivals, builds)
        key = (_count(give) - _count(take), _leader_risk(view, peer), peer)
        if answer[0] == "accept" and (best == None or key < best):
            best, choice = key, answer
    return choice

def trade(view, level, risk, aggression):
    seat, market = view["seat"], view["market"]
    offer = market["offer"]
    if "board" in view and "cost" in view and "totals" in view and not view["board"]["opening"]:
        if seat == view["active"]:
            if offer != None:
                if offer.get("proposed"):
                    return _judge_proposals(view, offer, *_plans(view))
                return _resolve_public(view, offer, *_plans(view))
            for move in view["menu"]:
                if move[0] in BUILD_NOW:
                    return None
            if _before_trade(view, risk):
                return None
            if view["partners"]:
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

def _before_trade(view, risk):
    public = view["board"]
    has_progress, has_routes = "progress" in public, "route" in public
    cards, routes = [], []
    for move in view["menu"]:
        if has_routes and move[0] in _ORDINARY_ROUTE_MOVES:
            routes.append(move)
        elif has_progress and move[0] == "progress-play":
            cards.append(move[1])
    if not cards and not routes:
        return False
    board = dict(public, scores=view.get("scores", []), goal=view.get("goal", 0), mine=view["mine"],
                 totals=view.get("totals", []), limits=view.get("limits", []), cost=view["cost"])
    ends = _route_context(board)
    if ends != None:
        for move in routes:
            if _ordinary_route(board, ends, move) >= 17:
                return True
    if cards:
        context = _progress_context(board)
        for card in cards:
            priority, _ = _cached_progress_play(card, board, context, ends, risk)
            if card in _PROGRESS_CARDS and "cards" in context["facts"] and priority > 1:
                return True
    return False


# specscore:implements feature/scout#req:progress
# The host supplies public facts and only the active seat's authorized menu.
_PROGRESS_CARDS = {
    "dialwright":8, "hoistwright":4, "bastion-works":5, "contour-survey":7, "catchment":6, "ward-clinic":6,
    "quarry-charter":7, "paver-crews":10, "forge-tutors":7, "right-of-way":6, "mustering-call":6,
    "quiet-inquiry":5, "border-writ":5, "seizure-order":8, "roving-levy":8, "pledge-levy":9, "tribute-feast":8,
    "quayside-barter":5, "tithe-audit":8, "market-steward":12, "convoy-license":5, "bulk-requisition":9,
    "guild-requisition":7,
}


def _progress_context(board):
    cache = board.get("routeCache", {})
    if "progressContext" in cache:
        return cache["progressContext"]
    p, facts = board["player"], board["progress"]
    mine = list(board.get("mine", []))
    mine += [0] * (len(CARDS) - len(mine))
    context = {"p":p, "facts":facts, "mine":mine, "plans":None, "yield":None, "units":None,
               "kindValues":{}, "giveValues":{}, "production":None}
    cache["progressContext"] = context
    return context


def _policy_plans(board, context):
    if context["plans"] == None:
        view = {"board":board, "cost":board.get("cost", {}), "mine":context["mine"], "scores":board.get("scores", [])}
        plans, _, _ = _plans(view)
        context["plans"] = [(cost, missing) for _, cost, _, missing in plans]
    return context["plans"]


def _kind_value(board, context, kind, amount=1):
    cache = context["kindValues"]
    key = (kind, amount)
    if key in cache:
        return cache[key]
    mine = context["mine"]
    weight = (6 if kind == 4 or kind >= 6 else 5) - min(3, mine[kind])
    benefits = [0]
    for cost, missing in _policy_plans(board, context):
        gain = min(amount, max(0, cost[kind] - mine[kind]))
        if gain:
            benefits.append(4 * gain + (8 if gain == missing else 0))
    cache[key] = max(0, amount * weight + max(benefits))
    return cache[key]


def _give_value(board, context, kind):
    cache = context["giveValues"]
    if kind in cache:
        return cache[kind]
    mine = context["mine"]
    weight = (6 if kind == 4 or kind >= 6 else 5) - min(4, mine[kind] - 1)
    protected = [0]
    for cost, missing in _policy_plans(board, context):
        if mine[kind] > 0 and mine[kind] <= cost[kind]:
            protected.append(16 if not missing else 5 if missing < 3 else 2)
    facts = context["facts"]
    if kind >= 6 and kind - 6 < len(facts.get("improvePrices", [])):
        price = facts["improvePrices"][kind - 6]
        if price and price == mine[kind]:
            protected.append(13)
    cache[kind] = weight + max(protected)
    return cache[kind]


def _productive_tiles(board, context):
    # Tile weights reflect the effect of one production unit for each seat.
    if context["yield"] == None:
        p, facts = context["p"], context["facts"]
        result = []
        for corners in facts.get("tiles", []):
            own, rivals = 0, 0
            for v in corners:
                owner, home = board["sites"][v]
                n = min(2, home)
                if owner == p:
                    own += n
                elif owner:
                    urgency = 2 if _winning(board, owner) else 1
                    rivals += n * urgency
            result.append((own, rivals))
        context["yield"] = result
    return context["yield"]


def _units(board, context):
    if context["units"] == None:
        by_seat = [[] for _ in board.get("scores", [0, 0])]
        knights = context["facts"].get("knights", [])
        for v, army in enumerate(knights):
            by_seat[board["sites"][v][0]].extend([(v, kid, rank, ready) for kid, rank, ready in army])
        context["units"] = by_seat
    return context["units"]


def _dice_values(board, context):
    p, facts = context["p"], context["facts"]
    values = [0] * 13
    for i, (kind, number) in enumerate(facts.get("terrain", [])):
        if kind >= 0 and i != facts.get("robber", -1):
            own, rival = _productive_tiles(board, context)[i]
            values[number] += own * _kind_value(board, context, kind) - 2 * rival
    # Seven produces nothing and can take cards from the deciding wallet.
    limit = _seat_value(board, "limits", p) or 7
    total = _count(context["mine"])
    values[7] = -4 - (total // 2 * 4 if total > limit else 0)
    return values


def _progress_dice(board, context, values, white, red):
    # The event die remains unknown. Red only affects possible deck eligibility.
    levels = context["facts"].get("levels", [])
    bonus = 0
    for seat, tracks in enumerate(levels):
        if _seat_value(board, "scores", seat):
            odds = len([n for n in tracks if n and red <= n + 1])
            bonus += odds * (2 if seat == context["p"] else -1)
    return 3 * values[white + red] + bonus


def _contour_tiles(board, context):
    facts = context["facts"]
    weights = _productive_tiles(board, context)
    robber = facts.get("robber", -1)
    tiles = {}
    for i, (kind, pip) in enumerate(facts.get("terrain", [])):
        if kind >= 0 and pip in (3, 4, 5, 9, 10, 11):
            own, rivals = weights[i] if i != robber else (0, 0)
            value = (own * _kind_value(board, context, kind) if own else 0) - 2 * rivals
            tiles[i] = (min(pip - 1, 13 - pip), value)
    return tiles


def _swap_value(tiles, a, b):
    if a not in tiles or b not in tiles:
        return 0
    pips_a, value_a = tiles[a]
    pips_b, value_b = tiles[b]
    return (pips_b - pips_a) * (value_a - value_b)


def _survey_gain(tiles):
    # Within each pip count, only the highest weight for a gain and the
    # lowest weight for a loss can be part of the best improving pair.
    low, high = {}, {}
    for pips, value in tiles.values():
        low[pips] = min(value, low.get(pips, value))
        high[pips] = max(value, high.get(pips, value))
    return max([0] + [(b - a) * (high[a] - low[b]) for a in high for b in low if a < b])


def _walls(board, context):
    walls, p = context["facts"].get("walls", []), context["p"]
    if not walls or len([v for v in walls if v == p]) >= 3:
        return []
    return [i for i, (owner, home) in enumerate(board["sites"]) if owner == p and home >= 2 and not walls[i]]


def _road_edges(board):
    if not board["stock"]:
        return []
    cache = board.get("routeCache", {})
    if "freeRoads" in cache:
        return cache["freeRoads"]
    p, sites = board["player"], board["sites"]
    taken, ends = {}, {}
    for a, b, owner in board["roads"]:
        taken[(a, b)] = True
        if owner == p:
            ends[a], ends[b] = True, True
    access = [owner == p or (not owner and v in ends) for v, (owner, _) in enumerate(sites)]
    roads = [(a, b) for a, b in board["edges"] if (a, b) not in taken and (access[a] or access[b])]
    cache["freeRoads"] = roads
    return roads


def _free_road_value(board, ends, move, growth):
    if move[0] != "progress-build":
        return 0
    if ends == None:
        return growth
    out = _route_outcome(board, ends, add=[move[1], move[2], board["player"]])
    points = _route_priority(board, out)
    if points < 0:
        return -1
    return points * 10 + growth


def _open_roads(board):
    sites, roads = board["sites"], board["roads"]
    degrees = {}
    for a, b, owner in roads:
        for v in (a, b):
            degrees[(v, owner)] = degrees.get((v, owner), 0) + 1
    return [["progress-remove", a, b] for a, b, owner in roads if any([
        degrees[(v, owner)] == 1 and sites[v][0] != owner for v in (a, b)
    ])]


def _removal_outcome(board, ends, road):
    if ends == None:
        return (0, 0, 0, False, False)
    a, b, owner = road
    p, route = board["player"], board["route"]
    length, holder = route["lengths"][owner], route["holder"]
    # An open road can shorten a trail by at most one. Test whether that loss
    # could transfer points before doing exact work. An open-road removal can
    # fill a vacant title when it leaves a sole qualifying leader.
    if length >= route["minimum"]:
        shortened = list(route["lengths"])
        shortened[owner] -= 1
        if _route_holder(shortened, holder, route["minimum"]) != holder:
            return _route_outcome(board, ends, remove=road)
    loss = owner == p and length >= 4 and _route_capacity(board, ends, a, b) > length
    return (holder, -int(loss), 0, False, False)


def _removal_values(menu, board, ends):
    p, roads = board["player"], board["roads"]
    owners = {(a, b):owner for a, b, owner in roads}
    network, outward, values, targets, kinds, rolls, reached = _map(board)
    # Compare moving a low-value branch to a productive expansion. Keep
    # connections that already reach a productive site.
    alternate = []
    for a, b in _road_edges(dict(board, stock=board["stock"] + 1)):
        src, dst = (a, b) if a in network else (b, a)
        alternate.append((_route(src, dst, outward, targets, board["stock"] + 1), src, a, b))
    ranked, relocation = [0] * len(menu), []
    for i, move in enumerate(menu):
        if move[0] != "progress-remove":
            continue
        a, b = move[1:3]
        owner = owners[(a, b)]
        outcome = _removal_outcome(board, ends, [a, b, owner])
        tactic = _route_priority(board, outcome) if ends != None else 0
        if tactic < 0:
            ranked[i] = -1
        elif owner != p:
            threat = max(0, _seat_value(board, "scores", owner))
            denies = 0
            if ends != None and _winning(board, owner):
                for v in (a, b):
                    if (not board["sites"][v][0] and ends["ends"][v].get(owner, 0) == 1 and
                        not any([board["sites"][y if x == v else x][1] for x, y in board["edges"] if v in (x, y)])):
                        denies = max(denies, min(25, _settlement_rank(board, v, kinds, rolls, values)))
            ranked[i] = tactic * 7 + min(6, threat) if tactic else denies
        else:
            exposed = (a, b) if ends == None else [v for v in (a, b) if ends["ends"][v].get(p, 0) == 1 and not board["sites"][v][0]]
            loss = max([0] + [_settlement_rank(board, v, kinds, rolls, values) if v in reached else
                              max([0] + [targets[n] // 2 for n in outward[v]]) for v in exposed])
            lost_length = -outcome[1]
            price = 3 * lost_length if ends != None and board["route"]["lengths"][p] >= 4 else 0
            options = [(value, x, y) for value, src, x, y in alternate if src not in exposed and (x, y) != (a, b)]
            ranked[i] = max(0, max([0] + [v for v, _, _ in options]) - loss - price - 8)
            if ends != None and options:
                relocation.append((lost_length, loss, i, a, b, options))
    # Check the two least damaging removals and up to four plausible extension
    # edges for each. The exact scorer verifies that a joint plan earns points.
    # Free-road selection recomputes from the actual board after the removal.
    if ends != None and board["route"]["holder"] != p:
        minimum = max(board["route"]["minimum"], 1 + max([n for seat, n in enumerate(board["route"]["lengths"]) if seat != p]))
        for _, _, i, a, b, options in sorted(relocation)[:2]:
            prospects = []
            for value, x, y in options:
                capacity = _route_capacity(board, ends, x, y, (a, b))
                if capacity >= minimum:
                    prospects.append((capacity, value, x, y))
            for _, _, x, y in sorted(prospects, reverse=True)[:4]:
                projected = _route_outcome(board, ends, add=[x, y, p], remove=[a, b, p])
                points = _route_priority(board, projected)
                if projected[0] == p and points > 0:
                    ranked[i] = max(ranked[i], 7 * points)
    return ranked


def _promotion_value(board, context, unit):
    if unit == None:
        return 0
    _, _, rank, ready = unit
    facts, p = context["facts"], context["p"]
    return 9 + rank + (8 if ready and facts.get("barbarians", 0) >= 5 else 0) + int(_winning(board, p))


def _promotable(board, context):
    p, facts = context["p"], context["facts"]
    owned = _units(board, context)[p]
    level = facts.get("levels", [])
    political = level[p][1] if level else 0
    return [unit for unit in owned if unit[1] not in facts.get("promoted", []) and unit[2] < 3 and
            (unit[2] < 2 or political >= 3) and len([u for u in owned if u[2] == unit[2] + 1]) < 2]


def _relocation_targets(board, seat, start):
    links = [[] for _ in board["sites"]]
    for a, b, p in board["roads"]:
        if p == seat:
            links[a].append(b)
            links[b].append(a)
    visited, queue = {start:True}, [start]
    for i in range(len(links)):
        if i >= len(queue):
            break
        for v in links[queue[i]]:
            if v not in visited and board["sites"][v][0] in (0, seat):
                visited[v] = True
                queue.append(v)
    return [v for v in queue[1:] if not board["sites"][v][0]]


def _placement_value(board, ends, v, rank=1):
    p = board["player"]
    if v < 0:
        return -10
    outcome = _route_outcome(board, ends, claim=(v, p))
    tactic = _route_priority(board, outcome) if ends != None else 0
    if tactic < 0:
        return -1000
    if not board.get("garrisons") and v in _map(board)[6]:
        tactic -= 1
    enemy_connections = 0 if ends == None else _count([n for seat, n in ends["ends"][v].items() if seat != p])
    return 5 * rank + enemy_connections + 10 * tactic


def _intrigue_value(board, context, ends, unit):
    v, _, rank, ready = unit
    p = context["p"]
    owner = board["sites"][v][0]
    retreats = _relocation_targets(board, owner, v) or [-1]
    vacate = v if _knight_vacates(board, v) else -1
    # The victim chooses its own retreat. Rate the least favorable legal result.
    interim = _route_outcome(board, ends, vacate=vacate)
    if ends != None and _route_priority(board, interim) < 0:
        return -1
    tactics = []
    for dst in retreats:
        outcome = _route_outcome(board, ends, claim=(dst, owner) if dst >= 0 else None, vacate=vacate)
        points = _route_priority(board, outcome) if ends != None else 0
        if points < 0:
            return -1
        tactics.append(points)
    # Clearing a knight from our road creates a productive site if spacing allows.
    adjacent = [b if a == v else a for a, b in board["edges"] if v in (a, b)]
    opens_site = (vacate >= 0 and board["income"][v] and
                  not any([board["sites"][i][1] for i in adjacent]))
    removal = (6 + 4 * rank + int(ready)) if retreats == [-1] else 0
    return 6 * min(tactics) + (10 if opens_site else 0) + removal


def _pledge_value(board, context, ends, seat):
    choices, p = _units(board, context)[seat], context["p"]
    if not choices:
        return 0
    # The target surrenders the knight of its choice. Price the weakest result.
    own = _units(board, context)[p]
    candidates = {v:True for a, b, owner in board["roads"] if owner == p for v in (a, b) if not board["sites"][v][0]}
    best_placement = max([0] + [_placement_value(board, ends, v) for v in candidates]) if len([u for u in own if u[2] == 1]) < 2 else 0
    scores = []
    for v, _, rank, ready in choices:
        outcome = _route_outcome(board, ends, vacate=v if _knight_vacates(board, v) else -1)
        tactic = _route_priority(board, outcome) if ends != None else 0
        if tactic < 0:
            return -1
        possible = best_placement
        if rank > 1 and candidates and len([u for u in own if u[2] == rank]) < 2:
            possible = max(possible, 5 * rank)
        scores.append(5 * tactic + 4 * rank + possible + int(ready))
    return min(scores)


def _eligible_rivals(board):
    p = board["player"]
    return [seat for seat in range(1, len(board.get("scores", []))) if seat != p and board["scores"][seat]]


def _rate_value(board, context, kind):
    rates, mine = context["facts"].get("rates", []), context["mine"]
    if kind >= len(rates) or rates[kind] <= 2 or mine[kind] < 2:
        return 0
    needed = 0
    # Do not plan to bank the last materials of a funded or close build.
    for cost, missing in _policy_plans(board, context):
        if missing <= 2:
            needed = max(needed, cost[kind])
    spare = max(0, mine[kind] - needed)
    if spare < 2:
        return 0
    saved = spare // 2 - spare // rates[kind]
    return 8 * saved + (2 if saved else 0)


def _merchant_winner(board, context):
    p, owner = context["p"], context["facts"].get("merchantSeat", 0)
    scores = list(board.get("scores", []))
    if owner == p or not scores:
        return 0
    if owner:
        scores[owner] -= 1
    scores[p] += 1
    return _projected_winner(board, scores)


def _merchant_value(board, context, i):
    facts = context["facts"]
    p, owner = context["p"], facts.get("merchantSeat", 0)
    kind = facts["terrain"][i][0]
    if kind < 0:
        # On the desert the merchant brings its point, but no better rate.
        return 0 if owner == p else 22 + (8 if owner else 0)
    works = (4 + 2 * context["mine"][kind] + _productive_tiles(board, context)[i][0])
    if i == facts.get("merchant", -1) and owner == p:
        return 0
    if owner == p:
        previous = facts["terrain"][facts["merchant"]][0]
        if previous < 0:
            return _rate_value(board, context, kind)
        if previous == kind:
            return 0
        return _rate_value(board, context, kind) - (4 + 2 * context["mine"][previous])
    return works + _rate_value(board, context, kind) + 22 + (8 if owner else 0)


def _public_production(board, context):
    if context["production"] == None:
        production = [[0 for _ in CARDS] for _ in board["scores"]]
        guilds = {0:6, 1:7, 5:8}
        p = context["p"]
        for v, (owner, home) in enumerate(board["sites"]):
            if owner not in (0, p) and home:
                row = production[owner]
                for kind, roll, commodity in board["income"][v]:
                    pips = min(roll - 1, 13 - roll)
                    row[kind] += pips
                    if commodity and home >= 2 and kind in guilds:
                        row[guilds[kind]] += pips
        context["production"] = production
    return context["production"]


def _monopoly_value(board, context, kind, rivals, risk):
    facts = context["facts"]
    mine = context["mine"]
    if not rivals or kind not in facts.get("kinds", range(len(mine))):
        return 0
    # Estimate opportunities from visible wallet sizes and production. Empty
    # wallets cannot pay. The target's exact resource counts stay private.
    total, evidence = 0, 0
    for seat in rivals:
        cards = _seat_value(board, "totals", seat)
        if not cards:
            continue
        total += cards
        pips = _public_production(board, context)[seat][kind]
        evidence += min(cards, 5) * min(6, pips)
    if total < (4 if kind < 6 else 5) - risk and not evidence:
        return 0
    copies = min(3 if kind < 6 else 2, max(1, (total + evidence // 3) // 6))
    return _kind_value(board, context, kind, copies) + min(12, evidence // 2) - (4 if kind >= 6 and not evidence else 0)


def _robber_value(board, context, i, levy):
    facts, p = context["facts"], context["p"]
    if i == facts.get("robber", -1) or i >= len(facts.get("tiles", [])):
        return -1
    kind, pip = facts["terrain"][i]
    own, rivals = _productive_tiles(board, context)[i]
    targets = {board["sites"][v][0]:True for v in facts["tiles"][i] if board["sites"][v][1]}
    victims = [seat for seat in targets if seat not in (0, p) and _seat_value(board, "totals", seat)]
    penalty = 4 * own * min(pip - 1, 13 - pip) if kind >= 0 else 0
    harm = 2 * rivals * min(pip - 1, 13 - pip) if kind >= 0 else 0
    loot = 5 * len(victims) if levy else 5 * int(bool(victims))
    return harm + loot - penalty


def _barter_value(board, context, seat, kind):
    if _winning(board, seat) or not _seat_value(board, "totals", seat):
        return -1
    own = context["mine"]
    if any([missing <= 1 and cost[kind] >= own[kind] for cost, missing in _policy_plans(board, context)]):
        return -1
    goods = [i for i in range(6, 9) if i in context["facts"].get("kinds", [])]
    least_gain = min([_kind_value(board, context, k) for k in goods]) if goods else 0
    return least_gain + min(5, _seat_value(board, "totals", seat) // 3) - _give_value(board, context, kind) + min(3, own[kind] - 1)



def _barter_benefit(board, context):
    kinds = [k for k in context["facts"].get("kinds", []) if k < 6 and context["mine"][k]]
    return max([0] + [_barter_value(board, context, seat, k) for seat in _eligible_rivals(board) for k in kinds])


def _cached_progress_play(card, board, context, ends, risk):
    scored = board.get("routeCache", {}).setdefault("cards", {})
    if card not in scored:
        scored[card] = _progress_play(card, board, context, ends, risk)
    return scored[card]


def _progress_play(card, board, context, ends, risk):
    if card not in _PROGRESS_CARDS or "cards" not in context["facts"]:
        return (8, 0)
    p, facts, mine = context["p"], context["facts"], context["mine"]
    rivals = _eligible_rivals(board)
    benefit, priority = 0, 8
    if card == "dialwright":
        values = _dice_values(board, context)
        scores = [_progress_dice(board, context, values, a, b) for a in range(1, 7) for b in range(1, 7)]
        benefit = max(scores) - _count(scores) // 36 - 20
    elif card == "hoistwright":
        if not facts.get("crane", 0) and any([owner == p and home >= 2 for owner, home in board["sites"]]):
            amounts = facts.get("improvePrices", [])
            use = [n for j, n in enumerate(amounts) if n >= 1 and mine[j + 6] >= n - 1]
            benefit = 8 * max(use) if use else 0
            priority = 15
    elif card == "bastion-works":
        if _walls(board, context):
            benefit = 8 + 5 * int(_count(mine) >= (_seat_value(board, "limits", p) or 7))
            priority = 12
    elif card == "contour-survey":
        benefit = _survey_gain(_contour_tiles(board, context)) - 2
    elif card in ("catchment", "quarry-charter"):
        kind = 4 if card == "catchment" else 1
        tiles = _productive_tiles(board, context)
        # A visible own hand is a lower bound on copies circulating. Treat the
        # remaining supply as uncertain and conserve the card when overstocked.
        gain = min(max(0, 19 - mine[kind]), 2 * len([i for i, tile in enumerate(facts.get("terrain", [])) if tile[0] == kind and tiles[i][0]]))
        value = _kind_value(board, context, kind, min(gain, 4)) if gain else 0
        benefit = value - (9 if mine[kind] >= 3 else 3)
    elif card == "ward-clinic":
        price = board.get("cost", {}).get("city", [])
        if price and not facts.get("clinic") and any([owner == p and home == 1 for owner, home in board["sites"]]):
            discount = [min(n, {1:2, 4:1}.get(i, n)) for i, n in enumerate(price)]
            if discount != price and not any(_deficit(mine, discount)):
                benefit = 15
                priority = 17
    elif card == "paver-crews":
        roads = [["progress-build", a, b] for a, b in _road_edges(board)]
        ranks = _rank(roads, board) if roads else []
        benefit = max([0] + [_free_road_value(board, ends, m, n) for m, n in zip(roads, ranks)])
        priority = 100 if benefit >= 1000 else 12
    elif card == "forge-tutors":
        benefit = _count([_promotion_value(board, context, u) for u in _promotable(board, context)][:2])
        priority = 10
    elif card == "right-of-way":
        benefit = max([0] + _removal_values(_open_roads(board), board, ends))
        priority = 100 if benefit >= 700 else 20 if benefit >= 100 else 10
    elif card == "mustering-call":
        units = _units(board, context)
        inactive = _count([rank for _, _, rank, ready in units[p] if not ready])
        danger = facts.get("barbarians", 0) >= 5
        cities = [(owner, home) for owner, home in board["sites"] if home >= 2]
        if danger and inactive:
            ready = [_count([rank for _, _, rank, ready in army if ready]) for army in units]
            has_city = any([owner == p and home == 2 for owner, home in cities])
            defend = has_city and _count(ready) < len(cities)
            highest_rival = max([0] + [ready[s] for s in rivals])
            earns_award = ready[p] <= highest_rival and ready[p] + inactive >= highest_rival
            benefit = inactive * 2 + (9 if defend else 0) + (9 if earns_award else 0)
        else:
            benefit = inactive * 2 - 3
        priority = 12 if danger else 8
    elif card == "quiet-inquiry":
        benefit = max([0] + [_inquiry_target(board, context, seat) for seat in rivals])
    elif card == "border-writ":
        our_ends = {v:True for a, b, owner in board["roads"] if owner == p for v in (a, b)}
        benefit = max([0] + [_intrigue_value(board, context, ends, u) for seat in rivals for u in _units(board, context)[seat] if u[0] in our_ends])
        priority = 20 if benefit >= 100 else 9
    elif card in ("seizure-order", "tribute-feast"):
        points = _seat_value(board, "scores", p)
        if card == "seizure-order":
            benefit = 4 * _count([_seat_value(board, "totals", s) // 2 for s in rivals if _seat_value(board, "scores", s) >= points]) - 3
        else:
            benefit = 5 * _count([min(2, _seat_value(board, "totals", s)) for s in rivals if _seat_value(board, "scores", s) > points])
    elif card == "roving-levy":
        if facts.get("robberOnline"):
            benefit = max([0] + [_robber_value(board, context, i, True) for i in range(len(facts.get("tiles", [])))]) - 2
    elif card == "pledge-levy":
        benefit = max([0] + [_pledge_value(board, context, ends, s) for s in rivals])
        priority = 20 if benefit >= 100 else 10
    elif card == "quayside-barter":
        benefit = _barter_benefit(board, context)
    elif card == "tithe-audit":
        benefit = max([0] + [_audit_target(board, context, s) for s in rivals])
    elif card == "market-steward":
        winner = _merchant_winner(board, context)
        if winner in (0, p):
            benefit = max([0] + [_merchant_value(board, context, i) for i, (own, _) in enumerate(_productive_tiles(board, context)) if own and facts["terrain"][i][0] >= 0])
            if facts.get("merchantSeat") != p:
                priority = 100 if winner == p else 19
    elif card == "convoy-license":
        benefit = max([0] + [_rate_value(board, context, k) for k in facts.get("kinds", [])])
    elif card in ("bulk-requisition", "guild-requisition"):
        benefit = max([0] + [_monopoly_value(board, context, k, rivals, risk) for k in facts.get("kinds", []) if (k < 6) == (card == "bulk-requisition")])
        # At ordinary risk a speculative single card is worth conserving.
        benefit -= 8 - risk
    return _timed_card(priority, benefit)


def _timed_card(priority, benefit):
    return (priority, benefit) if benefit > 0 else (-1, 0)


def _inquiry_target(board, context, seat):
    count = _seat_value(context["facts"], "cards", seat)
    return 3 * count + min(7, _seat_value(board, "scores", seat)) if count else -1


def _audit_target(board, context, seat):
    size = _seat_value(board, "totals", seat)
    points = _seat_value(board, "scores", seat)
    return 6 * min(2, size) + points if size and points > _seat_value(board, "scores", context["p"]) else -1


def _progress_choice(menu, board, ends, risk):
    context = _progress_context(board)
    p, facts = context["p"], context["facts"]
    phase, data = facts["phase"], facts.get("context")
    if len(menu) == 1:
        return 0
    if phase in ("road", "development-roadworks"):
        growth = _rank(menu, board)
        values = [_free_road_value(board, ends, m, n) for m, n in zip(menu, growth)]
        return values.index(max(values))
    if phase == "remove-road":
        values = _removal_values(menu, board, ends)
        return values.index(max(values))
    dice = _dice_values(board, context) if phase in ("white", "red") else []
    contour = _contour_tiles(board, context) if phase in ("number-first", "number-second") else {}
    safe_merchant = phase != "merchant" or _merchant_winner(board, context) in (0, p)
    best, choice = -1000000, 0
    for i, move in enumerate(menu):
        kind = move[0]
        value = 0 if kind == "progress-pass" else -1
        if kind == "progress-die" and phase == "white":
            value = max([_progress_dice(board, context, dice, move[1], red) for red in range(1, 7)])
        elif kind == "progress-die" and phase == "red" and type(data) == "int":
            value = _progress_dice(board, context, dice, data, move[1])
        elif kind == "progress-number" and phase == "number-first":
            value = max([0] + [_swap_value(contour, move[1], b) for b in contour])
        elif kind == "progress-number" and phase == "number-second" and type(data) == "int":
            value = _swap_value(contour, data, move[1])
        elif kind == "progress-wall":
            v = move[1]
            value = 6 + 2 * board["sites"][v][1] + _value(board["income"][v], {}, {}, True)
        elif kind == "progress-promote":
            unit = [u for u in _units(board, context)[p] if u[:2] == tuple(move[1:3])]
            value = _promotion_value(board, context, unit[0]) if unit else 1
        elif kind == "progress-merchant" and safe_merchant:
            value = _merchant_value(board, context, move[1])
        elif kind == "progress-kind" and phase == "fleet":
            value = _rate_value(board, context, move[1])
        elif kind == ("progress-kind" if phase == "relief" else "development-resource") and phase in ("relief", "development-harvest"):
            value = _kind_value(board, context, move[1])
        elif (kind == "progress-kind" and phase in ("resource", "commodity")) or (kind == "development-resource" and phase == "development-levy"):
            value = _monopoly_value(board, context, move[1], _eligible_rivals(board), risk)
        elif kind == "progress-seat" and phase == "inquiry-seat":
            value = _inquiry_target(board, context, move[1])
        elif kind == "progress-seat" and phase == "audit-seat":
            value = _audit_target(board, context, move[1])
        elif kind == "progress-seat" and phase == "pledge-seat":
            value = _pledge_value(board, context, ends, move[1])
        elif kind == "progress-take-card":
            card = move[1]
            value = _PROGRESS_CARDS.get(card, 0)
            if card in ("catchment", "quarry-charter", "mustering-call", "convoy-license", "ward-clinic"):
                priority, benefit = _progress_play(card, board, context, ends, risk)
                value += min(9, benefit // 2) if priority > 0 else 0
        elif kind == "progress-take":
            value = _kind_value(board, context, move[1]) + min(2, move[2] - 1)
        elif kind == "progress-displace":
            owner = board["sites"][move[1]][0]
            unit = [u for u in _units(board, context)[owner] if u[:2] == tuple(move[1:3])]
            value = _intrigue_value(board, context, ends, unit[0]) if unit else -1
        elif kind == "progress-retreat":
            value = _placement_value(board, ends, move[1], data[1][1] if data else 1)
        elif kind == "progress-knight":
            v, kid = move[1:3]
            unit = [u for u in _units(board, context)[p] if u[:2] == (v, kid)]
            rank, ready = unit[0][2:] if unit else (1, False)
            vacate = v if _knight_vacates(board, v) else -1
            outcome = _route_outcome(board, ends, vacate=vacate)
            value = 20 - 4 * rank - 3 * int(ready)
            if ends != None:
                tactic = _route_priority(board, outcome)
                value += -1000 if tactic < 0 else 4 * tactic
        elif kind == "progress-replace":
            value = _placement_value(board, ends, move[1], move[2])
        elif kind == "progress-offer":
            value = _barter_value(board, context, move[1], move[2])
        elif kind == "progress-reply":
            value = _kind_value(board, context, move[2]) - _give_value(board, context, move[1])
        elif kind == "progress-give":
            value = -_give_value(board, context, move[1])
        elif kind == "progress-robber":
            value = _robber_value(board, context, move[1], phase == "robber-levy")
        elif kind == "progress-steal":
            value = _seat_value(board, "scores", move[1]) + min(4, _seat_value(board, "totals", move[1]))
        elif kind == "progress-pillage":
            value = -_value(board["income"][move[1]], {}, {}, True)
        elif kind == "progress-discard":
            value = -_PROGRESS_CARDS.get(move[1], 0)
        elif kind == "progress-reward":
            levels = facts.get("levels", [])
            # Select the deck we are least likely to reach with improvement levels.
            value = 8 - levels[p][move[1]] if levels else 0
        if value > best:
            best, choice = value, i
    return choice
