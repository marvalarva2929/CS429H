#include <stdio.h>
#include <stdlib.h>
#include <stddef.h>
#include <string.h>
#include <math.h>
#include "convert.h"

#define MAX(a, b) (((a) > (b)) ? (a) : (b))

char * nzero32 = "10000000000000000000000000000000";
char * zero32 =  "00000000000000000000000000000000";
char * inf32 =   "01111111100000000000000000000000";
char * ninf32 =  "11111111100000000000000000000000";
char * nan32 =   "01111111100000000000100000000000";

char * nzero64 = "1000000000000000000000000000000000000000000000000000000000000000";
char * zero64 =  "0000000000000000000000000000000000000000000000000000000000000000";
char * inf64 =   "0111111111110000000000000000000000000000000000000000000000000000";
char * ninf64 =  "1111111111110000000000000000000000000000000000000000000000000000";
char * nan64 =   "0111111111110000000000000000000000000000000000000000000010100000";

double parseBinary(char * str) { // turn binary -> decimal
	if (strlen(str) == 32){
		float ans = str[0] == '1' ? -1 : 1;
		int istr = 0;
		for (int i = 0; i < 31; i++)
			istr += (str[i] == '1'), istr*=2;
		istr += str[31];

		if (!strcmp(str, nzero32)) {
			printf("-0\n");
			return -0.0;
		}
		if (!strcmp(str, zero32)) {
			printf("+0\n");
			return 0.0;
		} 
		if (!strcmp(str, inf32)) return 1.0f/0.0f;
		if (!strcmp(str, ninf32)) return -1.0f/0.0f;
		if ((istr & 0x7F800000) == 0x7F800000 && ((istr & 0x007FFFFF) != 0)) { 
			printf("NaN\n");
			return 0.0;
		}

		int exponent = 0;
		for (int i = 0; i < 8; i++)
			exponent += (int)(str[i+1] == '1'), exponent <<= 1;
		exponent >>= 1;

		float mantissa = 0;
		float add = 0.5;
		for (int i = 0; i < 23; i++)
			mantissa += (add * (str[i+9] == '1')), add /= 2;

		if (exponent != 0) mantissa += 1;
		else exponent++;

		exponent -= 127;
		while (exponent < 0)
			mantissa /= 2, exponent++;
		while (exponent > 0)
			mantissa *= 2, exponent--;

		return ans == -1 ? -mantissa : mantissa;

	} else {
		float ans = str[0] == '1' ? -1 : 1;
		long long istr = 0;
		for (int i = 0; i < 63; i++)
			istr += (str[i] == '1'), istr*=2;
		istr += str[63];

		if (!strcmp(str, nzero64)) {
			printf("-0\n");
			return 0;
		}
		if (!strcmp(str, zero64)){
			printf("+0\n");
			return 0;
		} 
		if (!strcmp(str, inf64)) return 1.0/0.0;
		if (!strcmp(str, ninf64)) return -1.0/0.0;
		if ((istr & 0x7FF0000000000000) == 0x7FF0000000000000 && ((istr & 0x000FFFFFFFFFFFFF) != 0)) {
			printf("NaN\n");
			return 0;
		}

		int exponent = 0;
		for (int i = 0; i < 11; i++)
			exponent += (int)(str[i+1] == '1'), exponent <<= 1;
		exponent >>= 1;
		
		double mantissa = 0;
		double add = 0.5;
		for (int i = 0; i < 52; i++)
			mantissa += (add * (str[i+12] == '1')), add /= 2;
		
		if (exponent != 0) mantissa += 1;
		else exponent++;


		exponent -= 1023;
		while (exponent < 0)
			mantissa /= 2, exponent++;
		while (exponent > 0)
			mantissa *= 2, exponent--;

		return (ans == -1 ? -mantissa : mantissa);
	}
}

char * parseDec(char * str, int p) { // turn decimal -> binary 
	if (!p) {
		if (strcmp(str, "-0.0") == 0) return nzero32;
		if (strcmp(str, "0.0") ==  0) return zero32;

		char * ret = malloc(33*sizeof(char));

		int ans = 0;

		float f = custom_strtof(str);
		if (f < 0) ans = 1, f *= -1;
	
		
		int cnt = 0;
		float iff;
		while (modff(f, &iff) != 0 && cnt < 50) {
			f *= 2, cnt++;	
		}
		
		char mantissa[24] = {0};
		char exponent[9] = {0};

		int c2 = 0;
		while (iff > 0) {
			iff /= 2;
			c2++;
			if (iff < 1) break;
		}

		cnt *= -1;
		int exp = cnt + c2 - 1;
		int off = MAX(0, -126 - exp); // adjusting for denormalized numbers
		

		exp = MAX(exp, -127);
		exp += 127;

		for (int i = 0; i < 8; i++) {
			exponent[7-i] = (char)(exp%2 + '0');
			exp >>= 1;
		}
		exponent[8] = '\0';
		
		modff(f, &iff);
		for (int i = 0; i < 24; i++) mantissa[i] = '0';
		
		for (int i = c2 - 2 + off; i >= 0; i--) {
			if (i < 24) mantissa[i] = (char)((fmodf(iff, 2.0) != 0.0f) + '0');
			iff = floor(iff/2);
		}
		mantissa[23] = '\0';

		for (int i = 0; i < 8; i++) {
			ans *= 2;
			ans += exponent[i] == '1' ? 1 : 0;
		}

		for (int i = 0; i < 23; i++) {
			ans *= 2;
			ans += mantissa[i] == '1' ? 1 : 0;
		}

		for (int i = 0; i < 32; i++) {
			ret[31 - i] = (ans%2) ? '1' : '0';
			ans >>= 1;
		}

		return ret;
	}	

		if (strcmp(str, "-0.0") == 0) return nzero64;
		if (strcmp(str, "0.0") ==  0) return zero64;

		char * ret = malloc(65*sizeof(char));

		long long ans = 0;

		double f = custom_strtod(str);
		if (f < 0) ans = 1, f *= -1;
	
		
		int cnt = 0;
		double iff;
		while (modf(f, &iff) != 0.0f) {
			f *= 2, cnt++;	
		}

		
		char mantissa[53] = {0};
		char exponent[12] = {0};

		int c2 = 0;
		while (iff > 0) {
			iff /= 2;
			c2++;
			if (iff < 1) break;
		}

		cnt *= -1;
		int exp = cnt + c2 - 1;
		int off = MAX(0, -1022 - exp); // adjusting for denormalized numbers
		

		exp = MAX(exp, -1023);
		exp += 1023;

		for (int i = 0; i < 11; i++) {
			exponent[10-i] = (char)(exp%2 + '0');
			exp >>= 1;
		}
		exponent[11] = '\0';
		
		for (int i = 0; i < 52; i++) mantissa[i] = '0';
		
		modf(f, &iff);
		for (int i = c2 - 2 + off; i >= 0; i--) {
			if (i < 53) mantissa[i] = (char)((fmod(iff, 2.0) != 0.0f) + '0');
			iff = floor(iff/2);
		}
		mantissa[52] = '\0';

		for (int i = 0; i < 11; i++) {
			ans *= 2;
			ans += exponent[i] == '1' ? 1 : 0;
		}

		for (int i = 0; i < 52; i++) {
			ans *= 2;
			ans += mantissa[i] == '1' ? 1 : 0;
		}

		for (int i = 0; i < 64; i++) {
			ret[63 - i] = (ans%2) ? '1' : '0';
			ans >>= 1;
		}

		return ret;
	return NULL;
}

int main(int argc, char **argv) {
	if (argc > 2)  {
		if (argv[1][1] == 's')
			printf("%s\n", parseDec(argv[2], 0));
		else printf("%s\n", parseDec(argv[2], 1));
	} else 			{
		double d = parseBinary(argv[1]);
		if (d == 0) return 0;
		printf("%.*e\n", 
				strlen(argv[1]) == 32 ? 5 : 11, 
				parseBinary(argv[1]));
	}

}
