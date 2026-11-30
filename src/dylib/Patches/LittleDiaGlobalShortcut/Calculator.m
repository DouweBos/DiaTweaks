// Maths typed in the floating bar shows its answer as the first row. A small parser of its own,
// since NSExpression raises on input it can't parse, and that would take Dia down.

#import "Patches/LittleDiaGlobalShortcut/Bar.h"

typedef struct {
    const unichar *text;
    NSUInteger at, length;
    BOOL failed;
} DPCalc;

static double DPCalcSum(DPCalc *c);

static unichar DPCalcPeek(DPCalc *c) {
    while (c->at < c->length && c->text[c->at] == ' ') c->at++;
    return c->at < c->length ? c->text[c->at] : 0;
}

static double DPCalcAtom(DPCalc *c) {
    unichar ch = DPCalcPeek(c);
    if (ch == '-' || ch == '+') {
        c->at++;
        double value = DPCalcAtom(c);
        return ch == '-' ? -value : value;
    }
    if (ch == '(') {
        c->at++;
        double value = DPCalcSum(c);
        if (DPCalcPeek(c) != ')') c->failed = YES;
        else c->at++;
        return value;
    }
    NSUInteger start = c->at;
    while (c->at < c->length && ((c->text[c->at] >= '0' && c->text[c->at] <= '9') || c->text[c->at] == '.')) c->at++;
    if (c->at == start) {
        c->failed = YES;
        return 0;
    }
    NSString *number = [NSString stringWithCharacters:c->text + start length:c->at - start];
    if ([number componentsSeparatedByString:@"."].count > 2) c->failed = YES;
    return number.doubleValue;
}

static double DPCalcPower(DPCalc *c) {
    double base = DPCalcAtom(c);
    if (DPCalcPeek(c) == '^') {
        c->at++;
        return pow(base, DPCalcPower(c));  // Right-associative: 2^3^2 is 2^9.
    }
    return base;
}

static double DPCalcProduct(DPCalc *c) {
    double value = DPCalcPower(c);
    for (unichar ch; (ch = DPCalcPeek(c)) == '*' || ch == '/' || ch == '%' || ch == 0x00D7 || ch == 0x00F7;) {
        c->at++;
        double next = DPCalcPower(c);
        if (ch == '*' || ch == 0x00D7) value *= next;
        else if (ch == '%') value = fmod(value, next);
        else value /= next;
    }
    return value;
}

static double DPCalcSum(DPCalc *c) {
    double value = DPCalcProduct(c);
    for (unichar ch; (ch = DPCalcPeek(c)) == '+' || ch == '-';) {
        c->at++;
        value = ch == '+' ? value + DPCalcProduct(c) : value - DPCalcProduct(c);
    }
    return value;
}

// nil unless the text is a calculation: a lone number, or anything with letters, isn't one.
NSString *DPBarCalculate(NSString *typed) {
    NSString *text = [typed stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ([text hasPrefix:@"="]) text = [text substringFromIndex:1];
    NSCharacterSet *operators = [NSCharacterSet characterSetWithCharactersInString:@"+-*/%^()×÷"];
    NSRange first = [text rangeOfCharacterFromSet:operators];
    if (!text.length || text.length > 200 || first.location == NSNotFound) return nil;
    if (first.location == 0 && [text rangeOfCharacterFromSet:operators options:0 range:NSMakeRange(1, text.length - 1)].location == NSNotFound) return nil;  // "-5"
    NSUInteger length = text.length;
    unichar *chars = calloc(length, sizeof(unichar));
    [text getCharacters:chars range:NSMakeRange(0, length)];
    DPCalc c = {chars, 0, length, NO};
    double value = DPCalcSum(&c);
    BOOL whole = !c.failed && DPCalcPeek(&c) == 0;
    free(chars);
    if (!whole || !isfinite(value)) return nil;
    static NSNumberFormatter *format;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        format = [NSNumberFormatter new];
        format.numberStyle = NSNumberFormatterDecimalStyle;
        format.usesGroupingSeparator = NO;
        format.maximumFractionDigits = 10;
        format.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });
    return [format stringFromNumber:@(value)];
}
