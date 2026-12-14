import json
from collections import deque

# 1) Kahn topological order for reactive callback chain:
#    cb1: slider.value -> filter.text
#    cb2: filter.text -> chart.figure
#    cb3: slider.value + filter.text -> summary.children
edges = [
    ("slider.value", "filter.text"),
    ("filter.text", "chart.figure"),
    ("slider.value", "summary.children"),
    ("filter.text", "summary.children"),
]
nodes = ["slider.value", "filter.text", "chart.figure", "summary.children"]
adj = {u: [] for u in nodes}
indeg = {u: 0 for u in nodes}
for u, v in edges:
    adj[u].append(v)
    indeg[v] += 1

q = deque([u for u in nodes if indeg[u] == 0])
topo = []
while q:
    u = q.popleft()
    topo.append(u)
    for v in adj[u]:
        indeg[v] -= 1
        if indeg[v] == 0:
            q.append(v)

# 2) Tabular filter (revenue >= 20.0) sum and mean parity
rows = [
    {"region": "north", "revenue": 15.0},
    {"region": "south", "revenue": 25.5},
    {"region": "east", "revenue": 42.0},
    {"region": "west", "revenue": 18.0},
    {"region": "north", "revenue": 31.5},
]
filtered = [r["revenue"] for r in rows if r["revenue"] >= 20.0]
rev_sum = sum(filtered)
rev_mean = rev_sum / len(filtered)

print(json.dumps({
    "topo_order": topo,
    "filtered_count": len(filtered),
    "revenue_sum": rev_sum,
    "revenue_mean": rev_mean,
}, indent=2))
