#include <math.h>

double custom_strtod(const char *str) {
    double val = 0.0;
    double divisor = 1.0;
    int sign = 1;
    int exponent = 0;
    int exp_sign = 1;

    // 1. Handle Sign
    if (*str == '-') {
        sign = -1;
        str++;
    } else if (*str == '+') {
        str++;
    }

    // 2. Process Integer Part
    while (*str >= '0' && *str <= '9') {
        val = val * 10.0 + (*str - '0');
        str++;
    }

    // 3. Process Fractional Part
    if (*str == '.') {
        str++;
        while (*str >= '0' && *str <= '9') {
            val = val * 10.0 + (*str - '0');
            divisor *= 10.0;
            str++;
        }
    }

    val = (val / divisor) * sign;

    // 4. Process Scientific Notation (e.g., 1.23e-4)
    if (*str == 'e' || *str == 'E') {
        str++;
        if (*str == '-') {
            exp_sign = -1;
            str++;
        } else if (*str == '+') {
            str++;
        }
        while (*str >= '0' && *str <= '9') {
            exponent = exponent * 10 + (*str - '0');
            str++;
        }
        // Apply the exponent: val * 10^(exp_sign * exponent)
        val *= pow(10.0, exp_sign * exponent);
    }

    return val;
}

// Float version simply calls the double version and casts
float custom_strtof(const char *str) {
    return (float)custom_strtod(str);
}
