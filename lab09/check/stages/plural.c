#include <stdio.h>
#include <locale.h>
#include <libintl.h>

#define _(message) gettext(message)

int main(void)
{
    const int counts[] = {1, 2, 4, 5, 11, 12, 14, 21, 22, 25};

    setlocale(LC_ALL, "");
    bindtextdomain(DOMAIN, LOCALEDIR);
    bind_textdomain_codeset(DOMAIN, "UTF-8");
    textdomain(DOMAIN);

    /* TRANSLATORS: Greeting shown before file counts. */
    puts(_("Welcome to the file counter tool."));
    puts(_("Counting files."));
    puts(_("Results are listed below."));
    for (unsigned int i = 0; i < sizeof(counts) / sizeof(counts[0]); ++i) {
        /* TRANSLATORS: %d is the number of files. */
        printf(ngettext("Count: %d file\n", "Count: %d files\n", counts[i]),
               counts[i]);
    }
    return 0;
}
