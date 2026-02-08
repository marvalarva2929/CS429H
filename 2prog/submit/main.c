#include <stdio.h>
#include "parse.h"

int getVal(int id, Curcuit * curcuit) {
	Gate * gate = &curcuit->allGates[id];
	if (gate->val != -1) return gate->val;

	int ret;
	switch (gate->type) {
		case AND:
			ret = 1;
			for (int i = 0; i < gate->numInputs; i++)
				ret &= getVal(gate->inputs[i], curcuit);
			break;

		case NOT:
			;
			ret = !getVal(gate->inputs[0], curcuit);
			break;

		case XOR:
			ret = 0;
			for (int i = 0; i < gate->numInputs; i++)
				ret ^= getVal(gate->inputs[i], curcuit);
			break;

		case OR:
			ret = 0;
			for (int i = 0; i < gate->numInputs; i++)
				ret |= getVal(gate->inputs[i], curcuit);
			break;

		case OUTPUT:
			ret = getVal(gate->inputs[0], curcuit);
			break;
	}
	gate->val = ret;
	
	return gate->val;
}

int main(int argc, char *argv[]) {
	Curcuit * curcuit = getCurcuit(argv[1]);
	// Loop through all possible input values
	// For each input, calculate the output in a top-down manner
	// print the output
	

	for (int i = 0; i < curcuit->numInputs; i++)
		printf("%d ", curcuit->inputs[i]);
	printf("|");
	for (int i = 0; i < curcuit->numOutputs; i++)
		printf(" %d", curcuit->outputs[i]);
	printf("\n");

	for (int i = 0; i < (1 << curcuit->numInputs); i++) {
		for (int j = 0; j < curcuit->numGates; j++)
			curcuit->allGates[j].val = -1;
		
		for (int j = 0; j < curcuit->numInputs; j++) {
			int bit = ((i>>(curcuit->numInputs -1 - j))&1);
			printf("%d ", bit);
			curcuit->allGates[curcuit->inputs[j]].val = bit;
		}	
		
		printf("|");

		for (int j = 0; j < curcuit->numOutputs; j++) {
			printf(" %d", getVal(curcuit->outputs[j], curcuit));
		}

		printf("\n");
	}
}
