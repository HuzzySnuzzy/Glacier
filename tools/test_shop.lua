-- tools/test_shop.lua: the shop's rules (GlacierModules/ShopRules).
--   lua5.1 tools/test_shop.lua .
local root = arg[1] or "."
local R = dofile(root .. "/src/ReplicatedStorage/GlacierModules/ShopRules.luau")
local n, bad = 0, 0
local function is(what, got, want)
	n = n + 1
	if got ~= want then bad = bad + 1 print(("FAIL: %s: %s, not %s"):format(what, tostring(got), tostring(want))) end
end

local items, wrong = R.Read({
	{ key = "double", kind = "pass", id = 11, name = "2x" }, { key = "crate", kind = "product", id = 12 }, { key = "later", kind = "pass" },
	{ key = "double", kind = "pass", id = 13 }, { key = "9x", kind = "pass" }, { key = "odd", kind = "gift" }, "no",
	{ key = "luck", kind = "product", id = 14, random = true }, { key = "same", kind = "pass", id = 11 }, { key = "neg", kind = "pass", id = -4 }, { key = "same2", kind = "product", id = 11 },
})
is("usable ones", #items, 4)
is("wrong ones", #wrong, 7)
is("no id is 0", items[3].id, 0)
is("its name, else its key", items[2].name, "crate")
is("found by key", R.Find(items, "crate"), items[2])
is("found by id and kind", R.ById(items, "pass", 11).key, "double")
is("the other kind's id is another thing", R.ById(items, "product", 11).key, "same2")
is("0 is nobody's id", R.ById(items, "pass", 0), nil)
is("nothing at all", #R.Read(nil), 0)

local save = {}
local function deal(o)
	local d = { item = items[2], here = true, section = save, receipt = "a", handler = {} }
	for k, v in pairs(o or {}) do if v == "nil" then d[k] = nil else d[k] = v end end
	return R.Deal(d)
end
is("a new one is given", deal(), "give")
is("not what is not sold here", deal({ item = "nil" }), "wait")
is("not to one who left", deal({ here = false }), "wait")
is("not before their save is in", deal({ section = "nil" }), "wait")
is("not with nobody to hand it over", deal({ handler = "nil" }), "wait")
R.Note(save, "a")
is("given, not written: written, not given again", deal({ unsaved = true }), "save")
is("given and written: done", deal(), "done")
is("...even with the pack gone", deal({ handler = "nil" }), "done")
is("another one is another", deal({ receipt = "b" }), "give")
for i = 1, 200 do R.Note(save, "r" .. i) end
is("they do not pile up", #save.receipts, R.KEEP)
is("the newest are kept", R.Had(save, "r200"), true)
is("the oldest go", R.Had(save, "a"), false)
print(("%d checks, %d failed"):format(n, bad))
if bad > 0 then os.exit(1) end
