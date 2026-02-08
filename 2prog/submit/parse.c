#include "parse.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

char * format(char * str) {
	char * format = malloc(sizeof(char)*10000);
	int j = 0;
	int len = strlen(str);
	for (int i = 0; i < len; i++)
		if (str[i] == '=') {
			j = i + 1;
			break;
		}
	
	int k = 0;
	for (int i = j; i < len; i++)
		if (isalnum(str[i]) || str[i] == ',')
			format[k++] = str[i];
	format[k] = '\0';

	return format;
}

int * intList(char * str, int size) {
	char cur[5000];
	cur[0] = '\0';
	int * ret = malloc(size * sizeof(int));
		
	int j = 0;
	int k = 0;
	for (int i = 0; i < strlen(str); i++)
		if (str[i] == ',') cur[k] = '\0', ret[j++] = atoi(cur), cur[0] = '\0', k = 0;
		else cur[k++] = str[i];
	if (strlen(cur) != 0) 
		ret[j] = atoi(cur);
	return ret;
}

int compareGates(void const * a, void const * b) {
	int *one = (int *) a;
	int *two = (int *) b;

	return *one - *two;
}

int getSize(char * str) {
	int i = 0;
	int ret = 0;
	while (str[i] != '\0')
		ret += str[i++] == ',';
	return ret;
}

Curcuit * getCurcuit(char * fileName) {
	Curcuit * ret = malloc(sizeof(Curcuit));	
	FILE * file = fopen(fileName, "r");
		
	char line[10000];
	int num = -2;
		
	int *outputs = malloc(sizeof(int) * 4000);
	int *inputs = malloc(sizeof(int) * 32);;
	Gate *allGates = malloc(sizeof(Gate) * 4000);;

	int numGates   = 0;
	int numInputs  = 0;
	int numOutputs = 0;

	if (file != null) {
		char ch;
		Gate * newGate;

		while (fgets(line, sizeof(line), file)) {
			num++;
			
			if (num >= 0) {
				char * formatted = null;
				switch (num % 6) {
					case 0:
						newGate = malloc(sizeof(Gate));
						break;
					case 1:
						formatted = format(line);
						newGate->type = 
								(!strcmp(formatted, "INPUT")) ? INPUT :
								(!strcmp(formatted, "OUTPUT")) ? OUTPUT :
								(!strcmp(formatted, "XOR")) ? XOR :
								(!strcmp(formatted, "AND")) ? AND :
								(!strcmp(formatted, "OR")) ? OR :
								(!strcmp(formatted, "NOT")) ? NOT : -1;
						break;
					case 2:
						formatted = format(line);
						int id = atoi(formatted);
						newGate->id = id;
						break;
					case 3:
						formatted = format(line);
						newGate->numInputs = getSize(formatted);
						if (newGate->numInputs != 0) newGate->inputs = intList(formatted, newGate->numInputs);
						else newGate->inputs = null;
						break;
					case 4:
						formatted = format(line);
						newGate->numOutputs = getSize(formatted);
						if (newGate->numOutputs != 0) newGate->outputs = intList(formatted, newGate->numOutputs);
						else newGate->outputs = null;
						break;
					case 5:
						allGates[numGates++] = *newGate;
						if (newGate->type == INPUT) inputs[numInputs++] = newGate->id;
						if (newGate->type == OUTPUT) outputs[numOutputs++] = newGate->id;
						free(newGate);
						break;
				}
				free(formatted);
			}
		}
	}

	Gate * orderedGates = malloc(sizeof(Gate) * (numGates+1));
	for (int i = 0; i < numGates; i++)
		orderedGates[allGates[i].id] = allGates[i];

	ret->outputs = outputs;
	ret->inputs = inputs;

	qsort(ret->outputs, numOutputs, sizeof(int), compareGates);
	qsort(ret->inputs, numInputs, sizeof(int), compareGates);

	ret->allGates = orderedGates;

	ret->numOutputs = numOutputs;
	ret->numInputs = numInputs;
	ret->numGates = numGates;
	
	fclose(file);
	return ret;
}
