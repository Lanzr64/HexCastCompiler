-- runhex demo.hex 10 -2.5  ->  $1 = 10, $2 = -2.5
-- $1 and %$1 push a number. %%$1 inserts it unescaped. Vectors: %($1, 0, $2).
require("hccCompiler").execute("runhex", arg)
