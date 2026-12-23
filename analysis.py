
from generate_data import build_dataset
data = build_dataset()


# 1. DAY PARTS

def day_part(hour):
    if 6 <= hour <= 10:
        return "Morning"
    elif 11 <= hour <= 15:
        return "Afternoon"
    elif 16 <= hour <= 20:
        return "Evening"
    else:
        return "Late night"


print("\n========== 1. DAY PARTS ==========")
for hour in [6, 10, 11, 15, 16, 20, 21, 23]:
    print(hour, ":", day_part(hour))

day_mismatches = 0
for order in data["orders"]:
    if order["day_part"] != day_part(order["order_hour"]):
        day_mismatches += 1

print("Day part mismatches:", day_mismatches)


# 2. LOOK-UPS AND STORE WITHOUT ORDERS

cluster_lookup = {}
for cluster in data["clusters"]:
    cluster_lookup[cluster["cluster_id"]] = (
        cluster["cluster_name"], cluster["city"]
    )

store_lookup = {}
for store in data["dark_stores"]:
    cluster_name, city = cluster_lookup[store["cluster_id"]]
    store_lookup[store["store_id"]] = (
        store["store_name"], cluster_name, city
    )

category_lookup = {}
for category in data["categories"]:
    category_lookup[category["category_id"]] = category["category_name"]

stores_with_orders = set()
for order in data["orders"]:
    stores_with_orders.add(order["store_id"])

print("\n========== 2. STORE LOOK-UP ==========")
for store_id, details in store_lookup.items():
    if store_id not in stores_with_orders:
        print("Store without orders:", store_id, details)

print("Total orders loaded:", len(data["orders"]))


# 3. REUSABLE STATISTICS FUNCTION

def segment_stats(rows):
    n = len(rows)

    if n == 0:
        return (0, 0, 0, 0, 0)

    compliant = 0
    total = 0
    frequency = {}

    for order in rows:
        delivery = order["delivery_minutes"]
        total += delivery

        if delivery <= 10:
            compliant += 1

        frequency[delivery] = frequency.get(delivery, 0) + 1

    mean = total / n

    squared_total = 0
    for order in rows:
        squared_total += (order["delivery_minutes"] - mean) ** 2

    std_dev = (squared_total / n) ** 0.5
    mode = min(frequency, key=lambda x: (-frequency[x], x))
    compliance = 100 * compliant / n

    return (n, compliance, mean, std_dev, mode)


print("\n========== 3. ALL ORDER STATISTICS ==========")
print(segment_stats(data["orders"]))

flag_mismatches = 0
for order in data["orders"]:
    calculated = 1 if order["delivery_minutes"] <= 10 else 0
    if calculated != order["within_10_min"]:
        flag_mismatches += 1

print("Compliance flag mismatches:", flag_mismatches)


# 4. SEGMENT TABLES

def make_table(key_function):
    groups = {}
    for order in data["orders"]:
        key = key_function(order)
        groups.setdefault(key, []).append(order)
    return groups


def print_table(title, groups):
    print("\n", title)
    print("Segment | Orders | Compliance % | Mean | Std Dev | Mode")

    for key in sorted(groups, key=str):
        stats = segment_stats(groups[key])
        print("{} | {} | {:.1f} | {:.2f} | {:.2f} | {}".format(
            key, stats[0], stats[1], stats[2], stats[3], stats[4]
        ))


hour_groups = make_table(lambda o: o["order_hour"])
cluster_groups = make_table(
    lambda o: store_lookup[o["store_id"]][1]
)
category_groups = make_table(
    lambda o: category_lookup[o["category_id"]]
)
day_groups = make_table(lambda o: o["day_part"])

print("\n========== 4. SEGMENT TABLES ==========")
print_table("BY HOUR", hour_groups)
print_table("BY CLUSTER", cluster_groups)
print_table("BY CATEGORY", category_groups)
print_table("BY DAY PART", day_groups)

eligible_hours = []
for hour, rows in hour_groups.items():
    if len(rows) >= 100:
        eligible_hours.append((segment_stats(rows)[1], hour))

eligible_hours.sort()
print("\nLowest compliance hour:", eligible_hours[0][1])
print("Highest compliance hour:", eligible_hours[-1][1])


# 5. CLUSTER AND DAY-PART CELLS

cell_groups = {}
for order in data["orders"]:
    cluster_name = store_lookup[order["store_id"]][1]
    key = (cluster_name, order["day_part"])
    cell_groups.setdefault(key, []).append(order)

print("\n========== 5. ALL 32 CELLS ==========")
print("Cell | Orders | Compliance % | Mean | Std Dev | Mode")

for key in sorted(cell_groups):
    stats = segment_stats(cell_groups[key])
    print("{} | {} | {:.1f} | {:.2f} | {:.2f} | {}".format(
        key, stats[0], stats[1], stats[2], stats[3], stats[4]
    ))

qualifying = []
non_qualifying = []

for key, rows in cell_groups.items():
    if len(rows) >= 100:
        qualifying.append((segment_stats(rows)[1], key, rows))
    else:
        non_qualifying.append((segment_stats(rows)[1], key, rows))

qualifying.sort(key=lambda x: (x[0], x[1]))

print("\nQualifying cells:", len(qualifying))
bottlenecks = qualifying[:3]

print("\n========== THREE BOTTLENECK PATTERNS ==========")
for rank, item in enumerate(bottlenecks, 1):
    compliance, key, rows = item
    late = 0

    for order in rows:
        if order["delivery_minutes"] > 10:
            late += 1

    print(rank, key, "Orders:", len(rows),
          "Compliance:", round(compliance, 1),
          "Late orders:", late)

if non_qualifying:
    non_qualifying.sort(key=lambda x: (x[0], x[1]))
    item = non_qualifying[0]
    print("\nLowest non-qualifying cell:", item[1],
          "Orders:", len(item[2]),
          "Compliance:", round(item[0], 1))


# 7. PICKING, RIDING AND CATEGORY ANALYSIS

all_pick_mean = sum(o["pick_minutes"] for o in data["orders"]) / len(data["orders"])
all_ride_mean = sum(o["ride_minutes"] for o in data["orders"]) / len(data["orders"])

print("\n========== 7. BOTTLENECK DIAGNOSIS ==========")
print("Overall picking mean:", round(all_pick_mean, 2))
print("Overall riding mean:", round(all_ride_mean, 2))

for compliance, key, rows in bottlenecks:
    pick_mean = sum(o["pick_minutes"] for o in rows) / len(rows)
    ride_mean = sum(o["ride_minutes"] for o in rows) / len(rows)

    pick_excess = pick_mean - all_pick_mean
    ride_excess = ride_mean - all_ride_mean

    if pick_excess >= 0.5 and pick_excess > ride_excess:
        stage = "picking"
    elif ride_excess >= 0.5 and ride_excess > pick_excess:
        stage = "riding"
    else:
        stage = "neither"

    print("\nCell:", key)
    print("Mean picking:", round(pick_mean, 2))
    print("Picking excess:", round(pick_excess, 2))
    print("Mean riding:", round(ride_mean, 2))
    print("Riding excess:", round(ride_excess, 2))
    print("Slow stage:", stage)

    cell_compliance = segment_stats(rows)[1]
    category_groups_in_cell = {}

    for order in rows:
        category = category_lookup[order["category_id"]]
        category_groups_in_cell.setdefault(category, []).append(order)

    category_driven = False

    for category, category_rows in category_groups_in_cell.items():
        if len(category_rows) >= 20:
            category_compliance = segment_stats(category_rows)[1]
            gap = cell_compliance - category_compliance

            print("Category:", category,
                  "Orders:", len(category_rows),
                  "Compliance:", round(category_compliance, 1),
                  "Gap:", round(gap, 1))

            if gap >= 20:
                category_driven = True
                other_orders = [
                    o for o in rows
                    if category_lookup[o["category_id"]] != category
                ]

                other_pick = (
                    sum(o["pick_minutes"] for o in other_orders) /
                    len(other_orders)
                ) if other_orders else 0

                category_pick = sum(
                    o["pick_minutes"] for o in category_rows
                ) / len(category_rows)

                print("Category mean picking:", round(category_pick, 2))
                print("Other orders mean picking:", round(other_pick, 2))

    print("Category-driven:", "yes" if category_driven else "no")


# 8. WEEKLY DECLINE BY CITY

print("\n========== 8. WEEKLY DECLINE BY CITY ==========")

bottleneck_keys = set(item[1] for item in bottlenecks)

cities = set()
for store_id, details in store_lookup.items():
    cities.add(details[2])


def weekly_stats(rows, weeks):
    selected = [
        o for o in rows if o["order_week"] in weeks
    ]
    return segment_stats(selected)[0], segment_stats(selected)[1]


for city in sorted(cities):
    city_orders = [
        o for o in data["orders"]
        if store_lookup[o["store_id"]][2] == city
    ]

    outside_orders = [
        o for o in city_orders
        if (store_lookup[o["store_id"]][1], o["day_part"])
        not in bottleneck_keys
    ]

    early = weekly_stats(city_orders, [1, 2])
    late = weekly_stats(city_orders, [7, 8])

    outside_early = weekly_stats(outside_orders, [1, 2])
    outside_late = weekly_stats(outside_orders, [7, 8])

    print("\nCITY:", city)
    print("All orders weeks 1-2:", early)
    print("All orders weeks 7-8:", late)
    print("All orders compliance fall:", round(early[1] - late[1], 1))

    print("Outside bottlenecks weeks 1-2:", outside_early)
    print("Outside bottlenecks weeks 7-8:", outside_late)
    print("Outside compliance fall:",
          round(outside_early[1] - outside_late[1], 1))

print("\n========== ANALYSIS COMPLETE ==========")
