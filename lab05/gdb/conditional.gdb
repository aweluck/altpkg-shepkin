set pagination off
set debuginfod enabled off
break progression.c:12 if index == 2
commands
  silent
  backtrace 3
  printf "DATA conditional index=%lu value=%lld step=%d\n", index, value, step
  continue
end
run 2 14 3 > /dev/null
