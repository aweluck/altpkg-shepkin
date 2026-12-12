#include "config.h"
#include <ctype.h>
#include <errno.h>
#include <rhash.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <unistd.h>
#ifdef HAVE_READLINE
#include <readline/readline.h>
#include <readline/history.h>
#endif

static char *read_command(void)
{
#ifdef HAVE_READLINE
    if (isatty(STDIN_FILENO)) {
        char *line = readline("rhasher> ");
        if (line && *line)
            add_history(line);
        return line;
    }
#endif
    char *line = NULL;
    size_t capacity = 0;
    ssize_t length = getline(&line, &capacity, stdin);
    if (length < 0) {
        free(line);
        return NULL;
    }
    if (length && line[length - 1] == '\n')
        line[length - 1] = '\0';
    return line;
}

static unsigned int algorithm(const char *name)
{
    if (!strcasecmp(name, "md5")) return RHASH_MD5;
    if (!strcasecmp(name, "sha1") || !strcasecmp(name, "sha-1")) return RHASH_SHA1;
    if (!strcasecmp(name, "sha256") || !strcasecmp(name, "sha-256")) return RHASH_SHA256;
    return 0;
}

static void process_command(char *line)
{
    char *name = strtok(line, " \t");
    if (!name)
        return;
    unsigned int id = algorithm(name);
    if (!id) {
        fprintf(stderr, "rhasher: unknown algorithm: %s\n", name);
        return;
    }
    char *argument = strtok(NULL, "");
    if (argument)
        while (isspace((unsigned char)*argument)) ++argument;
    if (!argument || !*argument) {
        fprintf(stderr, "rhasher: missing argument\n");
        return;
    }
    unsigned char digest[64];
    int status;
    if (*argument == '"') {
        ++argument;
        size_t length = strlen(argument);
        if (length && argument[length - 1] == '"')
            argument[--length] = '\0';
        status = rhash_msg(id, argument, length, digest);
    } else {
        status = rhash_file(id, argument, digest);
    }
    if (status < 0) {
        fprintf(stderr, "rhasher: %s: %s\n", argument, strerror(errno));
        return;
    }
    char result[129];
    int flags = isupper((unsigned char)name[0]) ? RHPR_BASE64 : RHPR_HEX;
    size_t size = rhash_print_bytes(result, digest, rhash_get_digest_size(id), flags);
    result[size] = '\0';
    puts(result);
}

int main(void)
{
    rhash_library_init();
    char *line;
    while ((line = read_command()) != NULL) {
        process_command(line);
        free(line);
    }
    return 0;
}
