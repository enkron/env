/*
 * define: look words up in the macOS Dictionary offline.
 *
 * Uses the public DictionaryServices call DCSCopyTextDefinition, which searches the dictionaries
 * enabled in Dictionary.app (in their Settings order) and returns the first match as plain text.
 */
#include <CoreServices/CoreServices.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void usage(FILE *out) {
    fputs("usage: define [WORD...]\n"
          "Look up WORD (joined with spaces) in the macOS Dictionary.\n"
          "Without arguments, look up each line of standard input.\n",
          out);
}

/* Print the definition of phrase; return 0 on a match, 1 otherwise. */
static int lookup(const char *phrase) {
    CFStringRef word = CFStringCreateWithCString(NULL, phrase, kCFStringEncodingUTF8);
    if (word == NULL) {
        fprintf(stderr, "define: invalid UTF-8: %s\n", phrase);
        return 1;
    }

    CFStringRef def = DCSCopyTextDefinition(NULL, word, CFRangeMake(0, CFStringGetLength(word)));
    CFRelease(word);
    if (def == NULL) {
        fprintf(stderr, "define: no match: %s\n", phrase);
        return 1;
    }

    CFIndex size =
        CFStringGetMaximumSizeForEncoding(CFStringGetLength(def), kCFStringEncodingUTF8) + 1;
    char *buf = malloc((size_t)size);
    int rc = 1;
    if (buf != NULL && CFStringGetCString(def, buf, size, kCFStringEncodingUTF8)) {
        puts(buf);
        rc = 0;
    } else {
        fprintf(stderr, "define: cannot convert definition: %s\n", phrase);
    }
    free(buf);
    CFRelease(def);
    return rc;
}

int main(int argc, char **argv) {
    int opt;
    while ((opt = getopt(argc, argv, "h")) != -1) {
        if (opt == 'h') {
            usage(stdout);
            return 0;
        }
        usage(stderr);
        return 2;
    }
    argc -= optind;
    argv += optind;

    if (argc > 0) {
        size_t len = 0;
        for (int i = 0; i < argc; i++)
            len += strlen(argv[i]) + 1;
        char *phrase = malloc(len);
        if (phrase == NULL) {
            perror("define");
            return 2;
        }
        phrase[0] = '\0';
        for (int i = 0; i < argc; i++) {
            if (i > 0)
                strcat(phrase, " ");
            strcat(phrase, argv[i]);
        }
        int rc = lookup(phrase);
        free(phrase);
        return rc;
    }

    int rc = 0;
    char *line = NULL;
    size_t cap = 0;
    ssize_t n;
    while ((n = getline(&line, &cap, stdin)) != -1) {
        while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r'))
            line[--n] = '\0';
        if (n == 0)
            continue;
        if (lookup(line) != 0)
            rc = 1;
    }
    free(line);
    return rc;
}
