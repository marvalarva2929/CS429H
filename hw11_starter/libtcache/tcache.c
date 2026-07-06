#include "tcache.h"
#include <stddef.h>

// STUDENT TODO: initialize cache with replacement policy
void init_cache(replacement_policy_e policy) {
	return;
}

// STUDENT TODO: implement read cache, using the l1 and l2 structure
uint8_t read_cache(uint64_t mem_addr, mem_type_t type) {
    return 0;
}

// STUDENT TODO: implement write cache, using the l1 and l2 structure
void write_cache(uint64_t mem_addr, uint8_t value, mem_type_t type) {
    return;
}

// STUDENT TODO: implement functions to get cache stats
cache_stats_t get_l1_instr_stats() {
    cache_stats_t stats = {0, 0};
    return stats;
}

cache_stats_t get_l1_data_stats() {
    cache_stats_t stats = {0, 0};
    return stats;
}

cache_stats_t get_l2_stats() {
    cache_stats_t stats = {0, 0};
    return stats;
}

// STUDENT TODO: implement a function returning a pointer to a specific cache line for an address
//               or null if the line is not present in the cache
cache_line_t* get_l1_instr_cache_line(uint64_t mem_addr) {
    return NULL;
}

cache_line_t* get_l1_data_cache_line(uint64_t mem_addr) {
    return NULL;
}

cache_line_t* get_l2_cache_line(uint64_t mem_addr) {
    return NULL;
}
