# specscore:implements feature/scout#req:choose
def score(kind, level, risk, aggression):
    return {
        "wait": 1, "timber": 9, "trade": 0, "remove": 0, "road": 5 + 2 * risk,
        "farm": 10, "improve": 10, "settle": 11, "city": 8 + 2 * level, "metropolis": 9 + 2 * level,
        "recruit": 3 + 2 * aggression, "promote": 4 + 2 * aggression,
        "move": 1, "attack": 9 + 4 * aggression,
        "capture": 6 + 3 * aggression, "defeat": 5 + 3 * aggression,
    }[kind]

def choose(menu, level, risk, aggression):
    if not menu:
        fail("empty menu")
    best, choice = -1, 0
    for i, move in enumerate(menu):
        points = score(move[0], level, risk, aggression)
        if points > best:
            best, choice = points, i
    return choice
