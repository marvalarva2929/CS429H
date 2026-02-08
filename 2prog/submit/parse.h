#pragma once
#define null NULL

typedef struct Gate Gate;
typedef struct Curcuit Curcuit;


struct Gate {
	int *inputs, *outputs;

	int numInputs;
	int numOutputs;

	int type;
	int id;
	int val;
};

struct Curcuit {
	int *outputs;
	int *inputs;
	Gate *allGates;

	int numGates;
	int numInputs;
	int numOutputs;
};

enum gateType {
	AND,
	OR,
	NOT,
	XOR,
	INPUT,
	OUTPUT
};

Curcuit * getCurcuit(char * fileName);



