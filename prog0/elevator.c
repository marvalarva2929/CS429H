#include <stddef.h>
#include <stdlib.h>
#include <stdio.h>
#include <time.h>

typedef struct Node Node;
typedef struct Person Person;
typedef struct Queue Queue;
typedef struct Elevator Elevator;

struct Node {
	Node * next;
	Node * prev;
	Person * person;
};

struct Queue {
	Node * Head;
	Node * Tail;
	int size;
};

struct Person {
	int desiredFloor;
	int currentFloor;
	int buttonPressed;
}; 

struct Elevator {
Queue * queue;
	int waitingTime;
	int curFloor;
	int v;
}; 

Node* newNode() {
	Node * ret = malloc(sizeof(Node));
	ret->next = NULL;
	ret->prev = NULL;
	ret->person = NULL;
	return ret;
}

Queue* newQueue() {
	Queue * ret = malloc(sizeof(Queue));
	ret->Head = NULL;
	ret->Tail = NULL;
	ret->size = 0;
	return ret;
}

Person* newPerson() {
	Person * ret = malloc(sizeof(Person));
	ret->desiredFloor = 0;
	ret->currentFloor = 0;
	ret->buttonPressed = 0;
	return ret;
}

Elevator* newElevator() {
	Elevator* ret = malloc(sizeof(Elevator));

	ret->queue = NULL;
	ret->curFloor = 0;
	ret->waitingTime = -1;
	ret->v = 1;

	return ret;
}

void add(Queue * queue, Person * person) {
	if (queue->size == 0) {
		queue->size++;
		Node * newHead = newNode();
		newHead->person = person;
		newHead->next = NULL;
		newHead->next = NULL;

		queue->Head = newHead;
		queue->Tail = newHead;
		return;
	}
	
	queue->size++;
	Node * tail = queue->Tail;
	Node * newTail = newNode();

	newTail->prev = tail;
	newTail->next = NULL;
	newTail->person = person; 

	tail->next = newTail;
	queue->Tail = newTail;

	return;
}

Person * pop(Queue * queue) {
	Person* ret = queue->Head->person;
	queue->Head = queue->Head->next;
	queue->size--;
	return ret;
}

int getrandom(int min, int max) {
	return min + (rand() % (max-min+1));
}

int compareAscending(const void *a, const void *b) {
    return (*(int *)a - *(int *)b);
}

int main() {
	Elevator elevators[8] = {0};
	Queue allPeople[151] = {0};

	double averageWaitTime = 0;
	double totalTime = 0;
	int totalPoeple = 0;
	int served = 0;

	srand(time(NULL));
	
	for (int i = 0; i < 8; i++) {
		Elevator* elevator = &elevators[i];
		elevator->queue = newQueue();
		elevator->curFloor = 0;
		elevator->waitingTime = -1;
		elevator->v = 1;
	}

	for (int t = 1; t <= 3600; t++) {
		int pfloor = getrandom(0, 4);
		int pup = getrandom(0, 4);
		
		totalPoeple += pfloor;
//		printf("time %d, people %d\n", t, pfloor);

		for (int i = 0; i < pfloor; i++) {
			Queue * queue = &allPeople[1];
			Person * person = newPerson();			

			person->buttonPressed = t;
			person->currentFloor = 1;
			person->desiredFloor = getrandom(2, 150);
			
			add(queue, person);
		}

		int floors[4] = {0};
		for (int i = 0; i < pup; i++) {
			floors[i] = getrandom(2, 150);
		}
		qsort(floors, pup, sizeof(int), compareAscending);
		
		for (int i = 0; i < pup; i++) {
			Queue * queue = &allPeople[floors[i]];

			Person * person = newPerson();
			person->buttonPressed = t;
			person->currentFloor = floors[i];
			person->desiredFloor = 1;

			add(queue, person);
		}

		for (int i = 0; i < 8; i++) {
			if (i*20 > t) continue;
			
			Elevator * elevator = &elevators[i];
			while (elevator->queue->size > 0 && elevator->queue->Head->person->desiredFloor == elevator->curFloor) {
				Person * front = pop(elevator->queue);
				totalTime += (t - front->buttonPressed);
				if (elevator->waitingTime == -1) elevator->waitingTime = 9;
			}

			while (allPeople[elevator->curFloor].size != 0 && elevator->queue->size < 20) {
				Person * front = pop(&allPeople[elevator->curFloor]);
				add(elevator->queue, front);
				averageWaitTime += (t - front->buttonPressed);
				served++;
				//printf("Dropped person off, from %d to %d\n", front->buttonPressed, t);
				if (elevator->waitingTime == -1) elevator->waitingTime = 9;
			}

			if (elevator->curFloor == 150) elevator->v = -1;
			if (elevator->curFloor == 0) elevator->v = 1;
			if (elevator->queue->size != 0) elevator->v = (elevator->queue->Head->person->desiredFloor > elevator->curFloor ? 1 : -1);
			if (elevator->waitingTime == -1) {
				elevator->curFloor += elevator->v;
			} else {
				elevator->waitingTime--;
			}
		}		
	}

	averageWaitTime /= totalPoeple;
	totalTime /= totalPoeple;

	printf("Average wait time: %f, Average total time: %f, served: %d\n", averageWaitTime, totalTime, served);
}

