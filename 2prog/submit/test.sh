
## test.sh

# Configuration: Update these lists with your file paths
# Ensure the indices match (e.g., inputs[0] corresponds to outputs[0])
inputs=("./test.txt" "./stress_test.txt")
outputs=("expected_output.txt" "stress_test_output.txt")

# Executable name from build.sh
EXE="./../src/hw2"

# Check if executable exists
if [ ! -f "$EXE" ]; then
    echo "Error: $EXE not found. Run ./build.sh first."
    exit 1
fi

echo "Starting tests..."
echo "-------------------"

for i in "${!inputs[@]}"; do
    input_file="${inputs[$i]}"
    expected_file="${outputs[$i]}"
    
    # Check if files exist before testing
    if [ ! -f "$input_file" ] || [ ! -f "$expected_file" ]; then
        echo "Skipping Test $((i+1)): File(s) missing."
        continue
    fi

    # Run the program and capture output in a temporary file
    "$EXE" "$input_file" > temp_output.txt

    # Compare the actual output with the expected output
    if diff -q temp_output.txt "$expected_file" > /dev/null; then
        echo "Test $((i+1)) ($input_file): PASSED"
    else
        echo "Test $((i+1)) ($input_file): FAILED"
        echo "Differences found:"
        diff temp_output.txt "$expected_file"
    fi
done

# Cleanup
rm -f temp_output.txt
echo "-------------------"
echo "Tests complete."
