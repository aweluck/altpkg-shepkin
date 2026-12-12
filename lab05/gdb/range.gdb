set pagination off
set debuginfod enabled off
break progression.c:12 if index >= 1 && index <= 3
commands
  silent
  printf "DATA range index=%lu value=%lld\n", index, value
  continue
end
run 2 14 3 > /dev/null
