-- Compares the old weight format (tables of numbers) with the new one (1-byte codes in strings)
-- for the matrix-times-vector work in one GRU step, in the plain interpreter (jit off), which is
-- closer to how the calculator runs Lua. Run after ti_stub.lua.
jit.off()
local byte, char, unpack = string.byte, string.char, unpack
for _, H in ipairs({ 96, 192, 512 }) do
  local rowsT, rowsS, h = {}, {}, {}
  for j = 1, H do h[j] = math.random() * 2 - 1 end
  for i = 1, 3 * H do
    local t, c = {}, {}
    for j = 1, H do c[j] = math.random(1, 255) t[j] = (c[j] - 128) * 0.01 end
    rowsT[i], rowsS[i] = t, char(unpack(c))
  end
  local reps = math.max(5, math.floor(1500 * (96 / H) ^ 2))
  local t0 = os.clock()
  local acc = 0
  for _ = 1, reps do
    for i = 1, 3 * H do
      local row, a = rowsT[i], 0
      for j = 1, H do a = a + row[j] * h[j] end
      acc = acc + a
    end
  end
  local tTab = (os.clock() - t0) / reps
  t0 = os.clock()
  local acc2 = 0
  for _ = 1, reps do
    local S = 0
    for j = 1, H do S = S + h[j] end
    for i = 1, 3 * H do
      local s, d = rowsS[i], 0
      for j = 1, H, 8 do
        local x1, x2, x3, x4, x5, x6, x7, x8 = unpack(h, j, j + 7)
        local a1, a2, a3, a4, a5, a6, a7, a8 = byte(s, j, j + 7)
        d = d + a1 * x1 + a2 * x2 + a3 * x3 + a4 * x4 + a5 * x5 + a6 * x6 + a7 * x7 + a8 * x8
      end
      acc2 = acc2 + 0.01 * (d - 128 * S)
    end
  end
  local tStr = (os.clock() - t0) / reps
  print(string.format("H=%3d: tables %.2f ms/step, 1-byte strings %.2f ms/step (%.2fx), results agree: %s",
    H, tTab * 1000, tStr * 1000, tTab / tStr, tostring(math.abs(acc - acc2) < 1e-6 * math.max(1, math.abs(acc)))))
end
