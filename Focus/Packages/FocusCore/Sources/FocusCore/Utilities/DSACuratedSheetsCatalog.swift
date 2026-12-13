import Foundation

/// Offline curated DSA curriculum sheets seeded through `DSACSVImporter` on user selection.
public enum DSACuratedSheetsCatalog {
    public static func csv(forTemplateNamed name: String) -> String? {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "striver a2z", "striver's a2z", "striver a2z dsa":
            return striverA2ZCSV
        case "blind 75":
            return blind75CSV
        case "neetcode 150":
            return neetCode150CSV
        default:
            return nil
        }
    }

    public static let striverA2ZCSV = #"""
    title,topic,difficulty,url,tags,notes
    User Input / Output,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/input-output,"Things to Know in C++/Java/Python or any language, Basic",Lecture / Reference: https://youtu.be/EAR7De6Goz4?t=250
    Data Types,01 · Learn the Basics,Easy,https://takeuforward.org/data-structure/data-types,"Things to Know in C++/Java/Python or any language, Basic",Lecture / Reference: https://youtu.be/EAR7De6Goz4?t=755
    If Else statements,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/if-elseif,"Things to Know in C++/Java/Python or any language, Basic",Lecture / Reference: https://youtu.be/EAR7De6Goz4?t=1259
    Switch Statement,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/switch-case,"Things to Know in C++/Java/Python or any language, Basic",Lecture / Reference: https://youtu.be/EAR7De6Goz4
    For loops,01 · Learn the Basics,Easy,https://takeuforward.org/for-loop/understanding-for-loop/,Things to Know in C++/Java/Python or any language,Lecture / Reference: https://youtu.be/EAR7De6Goz4?t=3096
    While loops,01 · Learn the Basics,Easy,https://takeuforward.org/while-loop/while-loops-in-programming/,Things to Know in C++/Java/Python or any language,Lecture / Reference: https://youtu.be/EAR7De6Goz4?t=3459
    Functions (Pass by Reference and Value),01 · Learn the Basics,Easy,https://www.hackerrank.com/challenges/c-tutorial-functions/problem?isFullScreen=true,Things to Know in C++/Java/Python or any language,Lecture / Reference: https://youtu.be/EAR7De6Goz4?t=3677
    "What are arrays, strings?",01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/cpp,Things to Know in C++/Java/Python or any language,
    "Time Complexity [Learn Basics, and then analyse in next Steps]",01 · Learn the Basics,Easy,https://takeuforward.org/time-complexity/time-and-space-complexity-strivers-a2z-dsa-course/,Things to Know in C++/Java/Python or any language,
    Count Digits,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/count-all-digits-of-a-number,Know Basic Maths,Lecture / Reference: https://youtu.be/1xNbjMdbjug
    Reverse a Number,01 · Learn the Basics,Medium,https://leetcode.com/problems/reverse-integer,Know Basic Maths,Lecture / Reference: https://youtu.be/1xNbjMdbjug?t=930
    Check Palindrome,01 · Learn the Basics,Easy,https://leetcode.com/problems/palindrome-number,Know Basic Maths,Lecture / Reference: https://youtu.be/1xNbjMdbjug?t=1230
    GCD Or HCF,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/gcd-of-two-numbers,"Know Basic Maths, Basic",Lecture / Reference: https://youtu.be/1xNbjMdbjug?t=2684
    Armstrong Numbers,01 · Learn the Basics,Easy,https://leetcode.com/problems/armstrong-number,Know Basic Maths,Lecture / Reference: https://youtu.be/1xNbjMdbjug?t=1418
    Print all Divisors,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/divisors-of-a-number,Know Basic Maths,Lecture / Reference: https://youtu.be/1xNbjMdbjug?t=1580
    Check for Prime,01 · Learn the Basics,Medium,https://takeuforward.org/plus/dsa/problems/check-for-prime-number,Know Basic Maths,Lecture / Reference: https://youtu.be/1xNbjMdbjug?t=2381
    Understand recursion by print something N times,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/print-1-to-n-using-recursion,"Learn Basic Recursion, Basic",Lecture / Reference: https://www.youtube.com/watch?v=yVdKa8dnKiE&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9
    Print name N times using recursion,01 · Learn the Basics,Easy,https://takeuforward.org/recursion/print-name-n-times-using-recursion/,Learn Basic Recursion,Lecture / Reference: https://www.youtube.com/watch?v=un6PLygfXrA&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=2
    Print 1 to N using recursion,01 · Learn the Basics,Easy,https://takeuforward.org/recursion/introduction-to-recursion-understand-recursion-by-printing-something-n-times/,"Learn Basic Recursion, Basic",Lecture / Reference: https://www.youtube.com/watch?v=un6PLygfXrA&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=2
    Print N to 1 using recursion,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/print-n-to-1-using-recursion,Learn Basic Recursion,Lecture / Reference: https://www.youtube.com/watch?v=un6PLygfXrA&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=2
    Sum of first N numbers,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/sum-of-first-n-numbers,"Learn Basic Recursion, Basic",Lecture / Reference: https://www.youtube.com/watch?v=69ZCDFy-OUo&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=3
    Factorial of N numbers,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/factorial-of-a-given-number,Learn Basic Recursion,Lecture / Reference: https://www.youtube.com/watch?v=69ZCDFy-OUo&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=3
    Reverse an array,01 · Learn the Basics,Easy,https://leetcode.com/problems/reverse-string,Learn Basic Recursion,Lecture / Reference: https://www.youtube.com/watch?v=twuC1F6gLI8&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=4
    Check if a string is palindrome or not,01 · Learn the Basics,Easy,https://leetcode.com/problems/valid-palindrome,Learn Basic Recursion,Lecture / Reference: https://www.youtube.com/watch?v=twuC1F6gLI8&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=4
    Fibonacci Number,01 · Learn the Basics,Easy,https://leetcode.com/problems/fibonacci-number,Learn Basic Recursion,Lecture / Reference: https://www.youtube.com/watch?v=kvRjNm4rVBE&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=5
    Counting frequencies of array elements,01 · Learn the Basics,Easy,https://takeuforward.org/plus/dsa/problems/counting-frequencies-of-array-elements,Learn Basic Hashing,
    Find the highest/lowest frequency element,01 · Learn the Basics,Medium,https://leetcode.com/problems/frequency-of-the-most-frequent-element,Learn Basic Hashing,
    Hashing Theory,01 · Learn the Basics,Medium,https://takeuforward.org/hashing/hashing-maps-time-complexity-collisions-division-rule-of-hashing-strivers-a2z-dsa-course/,Learn Basic Hashing,
    Selection Sort,02 · Sorting Techniques,Easy,https://takeuforward.org/plus/dsa/problems/selection-sort,Sorting-I,Lecture / Reference: https://youtu.be/HGk_ypEuS24?t=167
    Bubble Sort,02 · Sorting Techniques,Easy,https://takeuforward.org/plus/dsa/problems/bubble-sort,Sorting-I,Lecture / Reference: https://youtu.be/HGk_ypEuS24?t=1061
    Insertion Sort,02 · Sorting Techniques,Easy,https://takeuforward.org/plus/dsa/problems/recursive-insertion-sort,Sorting-I,Lecture / Reference: https://youtu.be/HGk_ypEuS24?t=1900
    Merge Sort,02 · Sorting Techniques,Medium,https://takeuforward.org/plus/dsa/problems/merge-sorting,Sorting-II,Lecture / Reference: https://youtu.be/ogjf7ORKfd8
    Recursive Bubble Sort,02 · Sorting Techniques,Easy,https://takeuforward.org/plus/dsa/problems/recursive-bubble-sort,Sorting-II,
    Recursive Insertion Sort,02 · Sorting Techniques,Easy,https://takeuforward.org/plus/dsa/problems/recursive-insertion-sort,Sorting-II,
    Quick Sort,02 · Sorting Techniques,Medium,https://takeuforward.org/plus/dsa/problems/quick-sorting,Sorting-II,Lecture / Reference: https://youtu.be/WIrA4YexLRQ
    Largest Element in an Array,03 · Arrays,Easy,https://takeuforward.org/plus/dsa/problems/largest-element,"Easy, Basic",Lecture / Reference: https://youtu.be/37E9ckMDdTk?t=526
    Second Largest Element in an Array without sorting,03 · Arrays,Easy,https://takeuforward.org/plus/dsa/problems/second-largest-element,Easy,Lecture / Reference: https://youtu.be/37E9ckMDdTk?t=810
    Check if the array is sorted,03 · Arrays,Easy,https://leetcode.com/problems/check-if-array-is-sorted-and-rotated,Easy,Lecture / Reference: https://youtu.be/37E9ckMDdTk?t=17224
    Remove duplicates from Sorted array,03 · Arrays,Easy,https://leetcode.com/problems/remove-duplicates-from-sorted-array,Easy,Lecture / Reference: https://youtu.be/37E9ckMDdTk?t=1887
    Left Rotate an array by one place,03 · Arrays,Medium,https://leetcode.com/problems/rotate-array,Easy,Lecture / Reference: https://youtu.be/wvcQg43_V8U?t=61
    Left rotate an array by D places,03 · Arrays,Medium,https://leetcode.com/problems/rotate-array,Easy,Lecture / Reference: https://youtu.be/wvcQg43_V8U?t=485
    Move Zeros to end,03 · Arrays,Easy,https://leetcode.com/problems/move-zeroes,Easy,Lecture / Reference: https://youtu.be/wvcQg43_V8U?t=1633
    Linear Search,03 · Arrays,Easy,https://takeuforward.org/plus/dsa/problems/linear-search,"Easy, Basic",Lecture / Reference: https://youtu.be/wvcQg43_V8U?t=2465
    Find the Union,03 · Arrays,Medium,https://takeuforward.org/plus/dsa/problems/union-of-two-sorted-arrays,Easy,Lecture / Reference: https://youtu.be/wvcQg43_V8U?t=2584
    Find missing number in an array,03 · Arrays,Easy,https://leetcode.com/problems/missing-number,Easy,Lecture / Reference: https://youtu.be/bYWLJb3vCWY?t=57
    Maximum Consecutive Ones,03 · Arrays,Easy,https://leetcode.com/problems/max-consecutive-ones,Easy,Lecture / Reference: https://youtu.be/bYWLJb3vCWY?t=1124
    "Find the number that appears once, and other numbers twice.",03 · Arrays,Easy,https://leetcode.com/problems/single-number,Easy,Lecture / Reference: https://youtu.be/bYWLJb3vCWY?t=1369
    Longest subarray with given sum K(positives),03 · Arrays,Medium,https://takeuforward.org/plus/dsa/problems/longest-subarray-with-sum-k,Easy,Lecture / Reference: https://www.youtube.com/watch?v=frf7qxiN2qU&feature=youtu.be
    Longest subarray with sum K (Positives + Negatives),03 · Arrays,Medium,https://takeuforward.org/plus/dsa/problems/longest-subarray-with-sum-k,Easy,Lecture / Reference: https://www.youtube.com/watch?v=frf7qxiN2qU
    2Sum Problem,03 · Arrays,Easy,https://leetcode.com/problems/two-sum,Medium,Lecture / Reference: https://youtu.be/UXDSeD9mN-k
    Sort an array of 0's 1's and 2's,03 · Arrays,Medium,https://leetcode.com/problems/sort-colors,Medium,Lecture / Reference: https://youtu.be/tp8JIuCXBaU
    Majority Element (>n/2 times),03 · Arrays,Easy,https://leetcode.com/problems/majority-element,Medium,Lecture / Reference: https://youtu.be/nP_ns3uSh80
    "Kadane's Algorithm, maximum subarray sum",03 · Arrays,Medium,https://leetcode.com/problems/maximum-subarray,Medium,Lecture / Reference: https://www.youtube.com/watch?v=w_KEocd__20&list=PLgUwDviBIf0rPG3Ictpu74YWBQ1CaBkm2&index=5
    Print subarray with maximum subarray sum (extended version of above problem),03 · Arrays,Medium,https://takeuforward.org/plus/dsa/problems/kadane's-algorithm,Medium,Lecture / Reference: https://youtu.be/AHZpyENo7k4
    Stock Buy and Sell,03 · Arrays,Easy,https://leetcode.com/problems/best-time-to-buy-and-sell-stock,Medium,Lecture / Reference: https://youtu.be/excAOvwF_Wk
    Rearrange the array in alternating positive and negative items,03 · Arrays,Medium,https://leetcode.com/problems/rearrange-array-elements-by-sign,Medium,Lecture / Reference: https://youtu.be/h4aBagy4Uok
    Next Permutation,03 · Arrays,Medium,https://leetcode.com/problems/next-permutation,Medium,Lecture / Reference: https://youtu.be/JDOXKqF60RQ
    Leaders in an Array problem,03 · Arrays,Easy,https://takeuforward.org/plus/dsa/problems/leaders-in-an-array,Medium,Lecture / Reference: https://youtu.be/cHrH9CQ8pmY
    Longest Consecutive Sequence in an Array,03 · Arrays,Medium,https://leetcode.com/problems/longest-consecutive-sequence,Medium,Lecture / Reference: https://youtu.be/oO5uLE7EUlM
    Set Matrix Zeros,03 · Arrays,Medium,https://leetcode.com/problems/set-matrix-zeroes,Medium,Lecture / Reference: https://youtu.be/N0MgLvceX7M
    Rotate Matrix by 90 degrees,03 · Arrays,Medium,https://leetcode.com/problems/rotate-image,Medium,Lecture / Reference: https://youtu.be/Z0R2u6gd3GU
    Print the matrix in spiral manner,03 · Arrays,Medium,https://leetcode.com/problems/spiral-matrix,Medium,Lecture / Reference: https://youtu.be/3Zv-s9UUrFM
    Count subarrays with given sum,03 · Arrays,Medium,https://leetcode.com/problems/subarray-sum-equals-k,Medium,Lecture / Reference: https://www.youtube.com/watch?v=xvNwoz-ufXA&list=PLgUwDviBIf0oF6QL8m22w1hIDC1vJ_BHz&index=32
    Pascal's Triangle,03 · Arrays,Easy,https://leetcode.com/problems/pascals-triangle,Hard,Lecture / Reference: https://youtu.be/bR7mQgwQ_o8
    Majority Element (n/3 times),03 · Arrays,Medium,https://leetcode.com/problems/majority-element-ii,Hard,Lecture / Reference: https://youtu.be/vwZj1K0e9U8
    3-Sum Problem,03 · Arrays,Medium,https://leetcode.com/problems/3sum,Hard,Lecture / Reference: https://youtu.be/DhFh8Kw7ymk
    4-Sum Problem,03 · Arrays,Medium,https://leetcode.com/problems/4sum,Hard,Lecture / Reference: https://youtu.be/eD95WRfh81c
    Largest Subarray with 0 Sum,03 · Arrays,Medium,https://takeuforward.org/plus/dsa/problems/largest-subarray-with-sum-0,Hard,Lecture / Reference: https://www.youtube.com/watch?v=xmguZ6GbatA&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=23
    Count number of subarrays with given xor K,03 · Arrays,Medium,https://www.interviewbit.com/problems/subarray-with-given-xor,Hard,Lecture / Reference: https://youtu.be/eZr-6p0B7ME
    Merge Overlapping Subintervals,03 · Arrays,Medium,https://leetcode.com/problems/merge-intervals,Hard,Lecture / Reference: https://youtu.be/IexN60k62jo
    Merge two sorted arrays without extra space,03 · Arrays,Easy,https://leetcode.com/problems/merge-sorted-array,Hard,Lecture / Reference: https://youtu.be/n7uwj04E0I4
    Find the repeating and missing number,03 · Arrays,Easy,https://takeuforward.org/plus/dsa/problems/find-the-repeating-and-missing-number,Hard,Lecture / Reference: https://youtu.be/2D0D8HE6uak
    Count Inversions,03 · Arrays,Medium,https://takeuforward.org/plus/dsa/problems/count-inversions,Hard,Lecture / Reference: https://youtu.be/AseUmwVNaoY
    Reverse Pairs,03 · Arrays,Hard,https://leetcode.com/problems/reverse-pairs,Hard,Lecture / Reference: https://youtu.be/0e4bZaP3MDI
    Maximum Product Subarray,03 · Arrays,Medium,https://leetcode.com/problems/maximum-product-subarray,Hard,Lecture / Reference: https://youtu.be/hnswaLJvr6g
    Binary Search to find X in sorted array,04 · Binary Search,Easy,https://leetcode.com/problems/binary-search,BS on 1D Arrays,Lecture / Reference: https://youtu.be/MHf6awe89xw
    Implement Lower Bound,04 · Binary Search,Easy,https://takeuforward.org/plus/dsa/problems/lower-bound-,BS on 1D Arrays,Lecture / Reference: https://youtu.be/6zhGS79oQ4k
    Implement Upper Bound,04 · Binary Search,Easy,https://takeuforward.org/plus/dsa/problems/upper-bound,BS on 1D Arrays,Lecture / Reference: https://youtu.be/6zhGS79oQ4k
    Search Insert Position,04 · Binary Search,Easy,https://leetcode.com/problems/search-insert-position,BS on 1D Arrays,Lecture / Reference: https://youtu.be/6zhGS79oQ4k
    Floor/Ceil in Sorted Array,04 · Binary Search,Medium,https://takeuforward.org/plus/dsa/problems/floor-and-ceil-in-sorted-array,BS on 1D Arrays,Lecture / Reference: https://www.youtube.com/watch?v=6zhGS79oQ4k&list=PLgUwDviBIf0pMFMWuuvDNMAkoQFi-h0ZF&index=3
    Find the first or last occurrence of a given number in a sorted array,04 · Binary Search,Medium,https://leetcode.com/problems/find-first-and-last-position-of-element-in-sorted-array,BS on 1D Arrays,Lecture / Reference: https://youtu.be/hjR1IYVx9lY
    Count occurrences of a number in a sorted array with duplicates,04 · Binary Search,Easy,https://takeuforward.org/plus/dsa/problems/count-occurrences-in-a-sorted-array,BS on 1D Arrays,Lecture / Reference: https://youtu.be/hjR1IYVx9lY
    Search in Rotated Sorted Array I,04 · Binary Search,Medium,https://leetcode.com/problems/search-in-rotated-sorted-array,BS on 1D Arrays,Lecture / Reference: https://youtu.be/5qGrJbHhqFs
    Search in Rotated Sorted Array II,04 · Binary Search,Medium,https://leetcode.com/problems/search-in-rotated-sorted-array-ii,BS on 1D Arrays,Lecture / Reference: https://youtu.be/w2G2W8l__pc
    Find minimum in Rotated Sorted Array,04 · Binary Search,Medium,https://leetcode.com/problems/find-minimum-in-rotated-sorted-array,BS on 1D Arrays,Lecture / Reference: https://youtu.be/nhEMDKMB44g
    Find out how many times has an array been rotated,04 · Binary Search,Easy,https://takeuforward.org/plus/dsa/problems/find-out-how-many-times-the-array-is-rotated,BS on 1D Arrays,Lecture / Reference: https://youtu.be/jtSiWTPLwd0
    Single element in a Sorted Array,04 · Binary Search,Medium,https://leetcode.com/problems/single-element-in-a-sorted-array,BS on 1D Arrays,Lecture / Reference: https://youtu.be/AZOmHuHadxQ
    Find peak element,04 · Binary Search,Medium,https://leetcode.com/problems/find-peak-element,BS on 1D Arrays,Lecture / Reference: https://youtu.be/cXxmbemS6XM
    Find square root of a number in log n,04 · Binary Search,Easy,https://takeuforward.org/plus/dsa/problems/find-square-root-of-a-number,BS on Answers,Lecture / Reference: https://youtu.be/Bsv3FPUX_BA
    Find the Nth root of a number using binary search,04 · Binary Search,Medium,https://takeuforward.org/plus/dsa/problems/find-nth-root-of-a-number,BS on Answers,Lecture / Reference: https://youtu.be/rjEJeYCasHs
    Koko Eating Bananas,04 · Binary Search,Medium,https://leetcode.com/problems/koko-eating-bananas,BS on Answers,Lecture / Reference: https://youtu.be/qyfekrNni90
    Minimum days to make M bouquets,04 · Binary Search,Medium,https://leetcode.com/problems/minimum-number-of-days-to-make-m-bouquets,BS on Answers,Lecture / Reference: https://youtu.be/TXAuxeYBTdg
    Find the smallest Divisor,04 · Binary Search,Medium,https://leetcode.com/problems/find-the-smallest-divisor-given-a-threshold,BS on Answers,Lecture / Reference: https://youtu.be/UvBKTVaG6U8
    Capacity to Ship Packages within D Days,04 · Binary Search,Medium,https://leetcode.com/problems/capacity-to-ship-packages-within-d-days,BS on Answers,Lecture / Reference: https://youtu.be/MG-Ac4TAvTY
    Kth Missing Positive Number,04 · Binary Search,Easy,https://leetcode.com/problems/kth-missing-positive-number,BS on Answers,Lecture / Reference: https://youtu.be/uZ0N_hZpyps
    Aggressive Cows,04 · Binary Search,Easy,https://www.spoj.com/problems/AGGRCOW/,BS on Answers,Lecture / Reference: https://youtu.be/R_Mfw4ew-Vo
    Book Allocation Problem,04 · Binary Search,Medium,https://takeuforward.org/plus/dsa/problems/book-allocation-problem,BS on Answers,Lecture / Reference: https://youtu.be/Z0hwjftStI4
    Split array - Largest Sum,04 · Binary Search,Hard,https://leetcode.com/problems/split-array-largest-sum,BS on Answers,Lecture / Reference: https://www.youtube.com/watch?v=thUd_WJn6wk&list=PLgUwDviBIf0pMFMWuuvDNMAkoQFi-h0ZF&index=20
    Painter's partition,04 · Binary Search,Medium,https://takeuforward.org/plus/dsa/problems/painters-partition,BS on Answers,Lecture / Reference: https://www.youtube.com/watch?v=thUd_WJn6wk&list=PLgUwDviBIf0pMFMWuuvDNMAkoQFi-h0ZF&index=20
    Minimize Max Distance to Gas Station,04 · Binary Search,Hard,https://leetcode.com/problems/minimize-max-distance-to-gas-station,BS on Answers,Lecture / Reference: https://www.youtube.com/watch?v=kMSBvlZ-_HA&list=PLgUwDviBIf0pMFMWuuvDNMAkoQFi-h0ZF&index=21
    Median of 2 sorted arrays,04 · Binary Search,Hard,https://leetcode.com/problems/median-of-two-sorted-arrays,BS on Answers,Lecture / Reference: https://youtu.be/C2rRzz-JDk8
    Kth element of 2 sorted arrays,04 · Binary Search,Medium,https://takeuforward.org/plus/dsa/problems/kth-element-of-2-sorted-arrays,BS on Answers,Lecture / Reference: https://youtu.be/D1oDwWCq50g
    Find the row with maximum number of 1's,04 · Binary Search,Medium,https://takeuforward.org/plus/dsa/problems/find-row-with-maximum-1's,BS on 2D Arrays,Lecture / Reference: https://youtu.be/SCz-1TtYxDI
    Search in a 2 D matrix,04 · Binary Search,Medium,https://leetcode.com/problems/search-a-2d-matrix,BS on 2D Arrays,Lecture / Reference: https://youtu.be/JXU4Akft7yk
    Search in a row and column wise sorted matrix,04 · Binary Search,Medium,https://leetcode.com/problems/search-a-2d-matrix-ii,BS on 2D Arrays,Lecture / Reference: https://youtu.be/9ZbB397jU4k
    Find Peak Element (2D Matrix),04 · Binary Search,Medium,https://leetcode.com/problems/find-a-peak-element-ii,BS on 2D Arrays,Lecture / Reference: https://youtu.be/nGGp5XBzC4g?si=WCop5C6Azj5gAELH
    Matrix Median,04 · Binary Search,Hard,https://takeuforward.org/plus/dsa/problems/matrix-median,BS on 2D Arrays,Lecture / Reference: https://youtu.be/Q9wXgdxJq48?si=ScI_0uzJh7yg8nrX
    Remove outermost Paranthesis,05 · Strings,Easy,https://leetcode.com/problems/remove-outermost-parentheses,Basic and Easy String Problems,
    Reverse words in a given string / Palindrome Check,05 · Strings,Medium,https://leetcode.com/problems/reverse-words-in-a-string,Basic and Easy String Problems,
    Largest odd number in a string,05 · Strings,Easy,https://leetcode.com/problems/largest-odd-number-in-string,Basic and Easy String Problems,
    Longest Common Prefix,05 · Strings,Easy,https://leetcode.com/problems/longest-common-prefix,Basic and Easy String Problems,
    Isomorphic String,05 · Strings,Easy,https://leetcode.com/problems/isomorphic-strings,Basic and Easy String Problems,
    check whether one string is a rotation of another,05 · Strings,Easy,https://leetcode.com/problems/rotate-string,Basic and Easy String Problems,
    Check if two strings are anagram of each other,05 · Strings,Easy,https://leetcode.com/problems/valid-anagram,Basic and Easy String Problems,
    Sort Characters by frequency,05 · Strings,Medium,https://leetcode.com/problems/sort-characters-by-frequency,Medium String Problems,
    Maximum Nesting Depth of Paranthesis,05 · Strings,Easy,https://leetcode.com/problems/maximum-nesting-depth-of-the-parentheses,Medium String Problems,
    Roman Number to Integer and vice versa,05 · Strings,Easy,https://leetcode.com/problems/roman-to-integer,Medium String Problems,
    Implement Atoi,05 · Strings,Medium,https://leetcode.com/problems/string-to-integer-atoi,Medium String Problems,
    Count Number of Substrings,05 · Strings,Hard,https://leetcode.com/problems/subarrays-with-k-different-integers,Medium String Problems,
    Longest Palindromic Substring[Do it without DP],05 · Strings,Medium,https://leetcode.com/problems/longest-palindromic-substring,Medium String Problems,
    Sum of Beauty of all substring,05 · Strings,Medium,https://leetcode.com/problems/sum-of-beauty-of-all-substrings,Medium String Problems,
    Reverse Every Word in A String,05 · Strings,Medium,https://leetcode.com/problems/reverse-words-in-a-string,Medium String Problems,
    "Introduction to LinkedList, learn about struct, and how is node represented",06 · Linked Lists,Easy,https://takeuforward.org/linked-list/linked-list-introduction,Learn 1D LinkedList,Lecture / Reference: https://youtu.be/Nq7ok-OyEpg?si=9PR1o8OPRWil7fRA
    Inserting a node in LinkedList,06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/insertion-at-the-head-of-ll,"Learn 1D LinkedList, Basic",Lecture / Reference: https://youtu.be/VaECK03Dz-g?si=vHSwdf9jhE05adKM&t=1934
    Deleting a node in LinkedList,06 · Linked Lists,Medium,https://leetcode.com/problems/delete-node-in-a-linked-list,Learn 1D LinkedList,Lecture / Reference: https://youtu.be/VaECK03Dz-g?si=CRaBHbOo2bHFbOT5
    Find the length of the linkedlist [learn traversal],06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/find-the-length-of-the-linked-list,"Learn 1D LinkedList, Basic",Lecture / Reference: https://youtu.be/Nq7ok-OyEpg?si=xqQbukLfo2oZ6C6s&t=2240
    Search an element in the LL,06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/search-in-linked-list,Learn 1D LinkedList,Lecture / Reference: https://youtu.be/Nq7ok-OyEpg?si=WNXcIaXZ_B6cNq0s&t=2524
    "Introduction to DLL, learn about struct, and how is node represented",06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/introduction-to-doubly-ll,Learn Doubly LinkedList,Lecture / Reference: https://youtu.be/0eKMU10uEDI?si=uDnoj_C5ghEpNLvP
    Insert a node in DLL,06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/insert-node-before-head-in-dll,Learn Doubly LinkedList,Lecture / Reference: https://youtu.be/0eKMU10uEDI?si=J5a0pQTosimcO_aA&t=2684
    Delete a node in DLL,06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/delete-head-of-dll,Learn Doubly LinkedList,Lecture / Reference: https://youtu.be/0eKMU10uEDI?si=sE7jqrW46lfRHVLd&t=853
    Reverse a DLL,06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/reverse-a-doubly-linked-list,Learn Doubly LinkedList,Lecture / Reference: https://youtu.be/u3WUW2qe6ww?si=96Wwlju72IvmzkxE
    Middle of a LinkedList [TortoiseHare Method],06 · Linked Lists,Easy,https://leetcode.com/problems/middle-of-the-linked-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/7LjQ57RqgEc?si=ir_rRDio38rhamU_
    Reverse a LinkedList [Iterative],06 · Linked Lists,Easy,https://leetcode.com/problems/reverse-linked-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/D2vI2DNJGd8?si=RCaLSx01qR21IBdh
    Reverse a LL [Recursive],06 · Linked Lists,Easy,https://leetcode.com/problems/reverse-linked-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/D2vI2DNJGd8?si=RCaLSx01qR21IBdh
    Detect a loop in LL,06 · Linked Lists,Easy,https://leetcode.com/problems/linked-list-cycle,Medium Problems of LL,Lecture / Reference: https://youtu.be/wiOo4DC5GGA?si=zagt6O6tFXc4_3cx
    Find the starting point in LL,06 · Linked Lists,Medium,https://leetcode.com/problems/linked-list-cycle-ii,Medium Problems of LL,Lecture / Reference: https://youtu.be/2Kd0KKmmHFc?si=7UreDPRjRvapeVB0
    Length of Loop in LL,06 · Linked Lists,Medium,https://takeuforward.org/plus/dsa/problems/length-of-loop-in-ll,Medium Problems of LL,Lecture / Reference: https://youtu.be/I4g1qbkTPus?si=ONktpqewvx57T8pF
    Check if LL is palindrome or not,06 · Linked Lists,Easy,https://leetcode.com/problems/palindrome-linked-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/lRY_G-u_8jk?si=BpM8hRYvXSYyjl-G
    Segrregate odd and even nodes in LL,06 · Linked Lists,Medium,https://leetcode.com/problems/odd-even-linked-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/qf6qp7GzD5Q?si=JozAyXUdT8EJMSCQ
    Remove Nth node from the back of the LL,06 · Linked Lists,Medium,https://leetcode.com/problems/remove-nth-node-from-end-of-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/3kMKYQ2wNIU?si=DtFDnPU7z9HMz_GM
    Delete the middle node of LL,06 · Linked Lists,Medium,https://leetcode.com/problems/delete-the-middle-node-of-a-linked-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/ePpV-_pfOeI?si=Au9GsZkVO57j6SiN
    Sort LL,06 · Linked Lists,Medium,https://leetcode.com/problems/sort-list,Medium Problems of LL,Lecture / Reference: https://youtu.be/8ocB7a_c-Cc?si=Gv-Y8q8-WyARoV35
    Sort a LL of 0's 1's and 2's by changing links,06 · Linked Lists,Medium,https://takeuforward.org/plus/dsa/problems/sort-a-ll-of-0's-1's-and-2's,Medium Problems of LL,Lecture / Reference: https://youtu.be/gRII7LhdJWc?si=l3qRC7w3NhY7OAqw
    Find the intersection point of Y LL,06 · Linked Lists,Easy,https://leetcode.com/problems/intersection-of-two-linked-lists,Medium Problems of LL,Lecture / Reference: https://youtu.be/0DYoPz2Tpt4?si=L-uJs5yXUxj4VJM2
    Add 1 to a number represented by LL,06 · Linked Lists,Medium,https://takeuforward.org/plus/dsa/problems/add-one-to-a-number-represented-by-ll,Medium Problems of LL,Lecture / Reference: https://youtu.be/aXQWhbvT3w0?si=uRgU9S4r5cVmnUy7
    Add 2 numbers in LL,06 · Linked Lists,Medium,https://leetcode.com/problems/add-two-numbers,Medium Problems of LL,Lecture / Reference: https://youtu.be/XmRrGzR6udg?si=VYuZYUcaVCrZCgpA
    Delete all occurrences of a key in DLL,06 · Linked Lists,Medium,https://takeuforward.org/plus/dsa/problems/delete-all-occurrences-of-a-key-in-dll,Medium Problems of DLL,Lecture / Reference: https://youtu.be/Mh0NH_SD92k?si=tCYshBRi1upMqSVz
    Find pairs with given sum in DLL,06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/find-pairs-with-given-sum-in-doubly-linked-list,Medium Problems of DLL,Lecture / Reference: https://youtu.be/YitR4dQsddE?si=iZAC259hdngV_OxC
    Remove duplicates from sorted DLL,06 · Linked Lists,Easy,https://takeuforward.org/plus/dsa/problems/remove-duplicated-from-sorted-dll,Medium Problems of DLL,Lecture / Reference: https://youtu.be/YJKVTnOJXSY?si=AsZoNUoewetsBjr0
    Reverse LL in group of given size K,06 · Linked Lists,Hard,https://leetcode.com/problems/reverse-nodes-in-k-group,Hard Problems of LL,Lecture / Reference: https://youtu.be/lIar1skcQYI?si=_jFghHKX4eaK36a1
    Rotate a LL,06 · Linked Lists,Medium,https://leetcode.com/problems/rotate-list,Hard Problems of LL,Lecture / Reference: https://youtu.be/uT7YI7XbTY8?si=ZaChW3a68c_v54Is
    Flattening of LL,06 · Linked Lists,Medium,https://takeuforward.org/plus/dsa/problems/flattening-of-ll,Hard Problems of LL,Lecture / Reference: https://youtu.be/ykelywHJWLg?si=InMg9MmTHzY22NSR
    Clone a Linked List with random and next pointer,06 · Linked Lists,Medium,https://leetcode.com/problems/copy-list-with-random-pointer,Hard Problems of LL,Lecture / Reference: https://youtu.be/q570bKdrnlw?si=epZtpWvtNwuTf23o
    Recursive Implementation of atoi(),07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/string-to-integer-atoi,Get a Strong Hold,
    "Pow(x, n)",07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/powx-n,Get a Strong Hold,Lecture / Reference: https://youtu.be/l0YC3876qxg
    Count Good numbers,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/count-good-numbers,Get a Strong Hold,
    Sort a stack using recursion,07 · Recursion & Backtracking,Medium,https://takeuforward.org/plus/dsa/problems/sort-a-stack,Get a Strong Hold,
    Reverse a stack using recursion,07 · Recursion & Backtracking,Medium,https://takeuforward.org/plus/dsa/problems/reverse-a-stack,Get a Strong Hold,
    Generate all binary strings,07 · Recursion & Backtracking,Easy,https://takeuforward.org/plus/dsa/problems/generate-binary-strings-without-consecutive-1s,Subsequences Pattern,
    Generate Paranthesis,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/generate-parentheses,Subsequences Pattern,
    Print all subsequences/Power Set,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/subsets,Subsequences Pattern,Lecture / Reference: https://youtu.be/b7AYbpM5YrE
    Learn All Patterns of Subsequences (Theory),07 · Recursion & Backtracking,Hard,https://leetcode.com/problems/distinct-subsequences-ii,Subsequences Pattern,Lecture / Reference: https://www.youtube.com/watch?v=eQCS_v3bw0Q&list=PLgUwDviBIf0rGlzIn_7rsaR2FQ5e6ZOL9&index=7
    Count all subsequences with sum K,07 · Recursion & Backtracking,Medium,https://takeuforward.org/plus/dsa/problems/count-all-subsequences-with-sum-k,Subsequences Pattern,
    Check if there exists a subsequence with sum K,07 · Recursion & Backtracking,Medium,https://takeuforward.org/plus/dsa/problems/check-if-there-exists-a-subsequence-with-sum-k,Subsequences Pattern,
    Combination Sum,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/combination-sum,Subsequences Pattern,Lecture / Reference: https://www.youtube.com/watch?v=OyZFFqQtu98&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=49
    Combination Sum-II,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/combination-sum-ii,Subsequences Pattern,Lecture / Reference: https://www.youtube.com/watch?v=G1fRTGRxXU8&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=50
    Subset Sum-I,07 · Recursion & Backtracking,Medium,https://takeuforward.org/plus/dsa/problems/subsets-i,Subsequences Pattern,Lecture / Reference: https://www.youtube.com/watch?v=rYkfBRtMJr8&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=52
    Subset Sum-II,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/subsets-ii,Subsequences Pattern,Lecture / Reference: https://www.youtube.com/watch?v=RIn3gOkbhQE&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=53
    Combination Sum - III,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/combination-sum-iii,Subsequences Pattern,
    Letter Combinations of a Phone number,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/letter-combinations-of-a-phone-number,Subsequences Pattern,
    Palindrome Partitioning,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/palindrome-partitioning,Trying out all Combos / Hard,Lecture / Reference: https://www.youtube.com/watch?v=WBgsABoClE0&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=51
    Word Search,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/word-search,Trying out all Combos / Hard,
    N Queen,07 · Recursion & Backtracking,Hard,https://leetcode.com/problems/n-queens,Trying out all Combos / Hard,Lecture / Reference: https://www.youtube.com/watch?v=i05Ju7AftcM&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=57
    Rat in a Maze,07 · Recursion & Backtracking,Medium,https://takeuforward.org/plus/dsa/problems/rat-in-a-maze,Trying out all Combos / Hard,Lecture / Reference: https://www.youtube.com/watch?v=bLGZhJlt4y0&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=60
    Word Break,07 · Recursion & Backtracking,Medium,https://leetcode.com/problems/word-break,Trying out all Combos / Hard,
    M Coloring Problem,07 · Recursion & Backtracking,Medium,https://takeuforward.org/plus/dsa/problems/m-coloring-problem,Trying out all Combos / Hard,Lecture / Reference: https://www.youtube.com/watch?v=wuVwUK25Rfc&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=59
    Sudoko Solver,07 · Recursion & Backtracking,Hard,https://leetcode.com/problems/sudoku-solver,Trying out all Combos / Hard,Lecture / Reference: https://www.youtube.com/watch?v=FWAIf_EVUKE&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=58
    Expression Add Operators,07 · Recursion & Backtracking,Hard,https://leetcode.com/problems/expression-add-operators,Trying out all Combos / Hard,
    Introduction to Bit Manipulation [Theory],08 · Bit Manipulation,Easy,https://takeuforward.org/plus/dsa/problems/introduction-to-bits-and-tricks,Learn Bit Manipulation,Lecture / Reference: https://youtu.be/qQd-ViW7bfk?si=QtdNaRhHmZb08Mr8
    Check if the i-th bit is set or not,08 · Bit Manipulation,Easy,https://takeuforward.org/plus/dsa/problems/check-if-the-i-th-bit-is-set-or-not,Learn Bit Manipulation,Lecture / Reference: https://youtu.be/nttpF8kwgd4?si=x9o8PsYaA2XVZ9rV
    Check if a number is odd or not,08 · Bit Manipulation,Easy,https://takeuforward.org/plus/dsa/problems/check-if-a-number-is-odd-or-not,"Learn Bit Manipulation, Basic",Lecture / Reference: https://youtu.be/nttpF8kwgd4?si=x9o8PsYaA2XVZ9rV
    Check if a number is power of 2 or not,08 · Bit Manipulation,Easy,https://leetcode.com/problems/power-of-two,Learn Bit Manipulation,Lecture / Reference: https://youtu.be/nttpF8kwgd4?si=x9o8PsYaA2XVZ9rV
    Count the number of set bits,08 · Bit Manipulation,Medium,https://takeuforward.org/plus/dsa/problems/count-the-number-of-set-bits,Learn Bit Manipulation,Lecture / Reference: https://youtu.be/nttpF8kwgd4?si=x9o8PsYaA2XVZ9rV
    Set/Unset the rightmost unset bit,08 · Bit Manipulation,Easy,https://www.hackerrank.com/challenges/maximizing-xor,Learn Bit Manipulation,Lecture / Reference: https://youtu.be/nttpF8kwgd4?si=x9o8PsYaA2XVZ9rV
    Swap two numbers,08 · Bit Manipulation,Easy,https://takeuforward.org/plus/dsa/problems/swap-two-numbers,"Learn Bit Manipulation, Basic",Lecture / Reference: https://youtu.be/nttpF8kwgd4?si=x9o8PsYaA2XVZ9rV
    "Divide two integers without using multiplication, division and mod operator",08 · Bit Manipulation,Medium,https://leetcode.com/problems/divide-two-integers,Learn Bit Manipulation,Lecture / Reference: https://youtu.be/pBD4B1tzgVc?si=G9c5pEE-RrzeU6sz
    Count number of bits to be flipped to convert A to B,08 · Bit Manipulation,Easy,https://leetcode.com/problems/minimum-bit-flips-to-convert-number,Interview Problems,Lecture / Reference: https://youtu.be/OOdrmcfZXd8?si=rnkRVz1UiVBKWC69
    Find the number that appears odd number of times,08 · Bit Manipulation,Easy,https://leetcode.com/problems/single-number,Interview Problems,Lecture / Reference: https://youtu.be/sFBCAl8yBfE?si=fETk-BA0cvmF02rR
    Power Set,08 · Bit Manipulation,Medium,https://leetcode.com/problems/subsets,Interview Problems,Lecture / Reference: https://youtu.be/LqKaUv1G3_I?si=UXU_T5OsHiokPRvP
    Find xor of numbers from L to R,08 · Bit Manipulation,Easy,https://takeuforward.org/plus/dsa/problems/xor-of-numbers-in-a-given-range,Interview Problems,Lecture / Reference: https://youtu.be/WqGb7159h7Q?si=uGUEbNUUaIN_6Vvr
    Find the two numbers appearing odd number of times,08 · Bit Manipulation,Medium,https://takeuforward.org/plus/dsa/problems/single-number---iii,Interview Problems,Lecture / Reference: https://youtu.be/UA5JnV1J2sI?si=VFBRJyb3boZvx_r1
    Print Prime Factors of a Number,08 · Bit Manipulation,Medium,https://takeuforward.org/plus/dsa/problems/prime-factorisation-of-a-number,Advanced Maths,Lecture / Reference: https://youtu.be/LT7XhVdeRyg?si=6HkjQokJRPTFai21
    All Divisors of a Number,08 · Bit Manipulation,Easy,https://takeuforward.org/plus/dsa/problems/divisors-of-a-number,Advanced Maths,Lecture / Reference: https://youtu.be/Ae_Ag_saG9s?si=QQoDTW5DxyZ3Lfjg
    Sieve of Eratosthenes,08 · Bit Manipulation,Medium,https://leetcode.com/problems/count-primes,Advanced Maths,Lecture / Reference: https://youtu.be/g5Fuxn_AvSk?si=fv6Q-Po7wrMW0a5n
    Find Prime Factorisation of a Number using Sieve,08 · Bit Manipulation,Medium,https://takeuforward.org/plus/dsa/problems/prime-factorisation-of-a-number,Advanced Maths,Lecture / Reference: https://youtu.be/glKWkmKFlMw?si=3k5K5oq3FvKVrWLB
    "Power(n, x)",08 · Bit Manipulation,Medium,https://leetcode.com/problems/powx-n,Advanced Maths,Lecture / Reference: https://youtu.be/hFWckDXE-K8?si=lBoOx3qYcmGo_j5b
    Implement Stack using Arrays,09 · Stacks & Queues,Easy,https://takeuforward.org/plus/dsa/problems/implement-stack-using-arrays,Learning,Lecture / Reference: https://youtu.be/tqQ5fTamIN4?si=ofLt8Zt1ZvhikZ6w
    Implement Queue using Arrays,09 · Stacks & Queues,Easy,https://takeuforward.org/plus/dsa/problems/implement-queue-using-arrays,"Learning, Basic",Lecture / Reference: https://youtu.be/tqQ5fTamIN4?si=ofLt8Zt1ZvhikZ6w
    Implement Stack using Queue,09 · Stacks & Queues,Easy,https://leetcode.com/problems/implement-stack-using-queues,Learning,Lecture / Reference: https://youtu.be/tqQ5fTamIN4?si=ofLt8Zt1ZvhikZ6w
    Implement Queue using Stack,09 · Stacks & Queues,Easy,https://leetcode.com/problems/implement-queue-using-stacks,Learning,Lecture / Reference: https://youtu.be/tqQ5fTamIN4?si=ofLt8Zt1ZvhikZ6w
    Implement stack using Linkedlist,09 · Stacks & Queues,Easy,https://takeuforward.org/plus/dsa/problems/implement-stack-using-linkedlist,Learning,Lecture / Reference: https://youtu.be/tqQ5fTamIN4?si=ofLt8Zt1ZvhikZ6w
    Implement queue using Linkedlist,09 · Stacks & Queues,Easy,https://takeuforward.org/plus/dsa/problems/implement-queue-using-linkedlist,"Learning, Basic",Lecture / Reference: https://youtu.be/tqQ5fTamIN4?si=ofLt8Zt1ZvhikZ6w
    Check for balanced paranthesis,09 · Stacks & Queues,Easy,https://leetcode.com/problems/valid-parentheses,Learning,Lecture / Reference: https://youtu.be/xwjS0iZhw4I?si=UoyKpFn4Q3nf5h2R
    Implement Min Stack,09 · Stacks & Queues,Medium,https://leetcode.com/problems/min-stack,Learning,Lecture / Reference: https://youtu.be/NdDIaH91P0g?si=4_Jbsq5trFvfSdUY
    Infix to Postfix Conversion using Stack,09 · Stacks & Queues,Medium,https://takeuforward.org/plus/dsa/problems/infix-to-postfix-conversion,Prefix / Infix / PostFix Conversion Problems,Lecture / Reference: https://youtu.be/4pIc9UBHJtk?si=ryeVvQWpCgwbTQrh
    Prefix to Infix Conversion,09 · Stacks & Queues,Medium,https://takeuforward.org/plus/dsa/problems/prefix-to-infix-conversion,Prefix / Infix / PostFix Conversion Problems,Lecture / Reference: https://youtu.be/4pIc9UBHJtk?si=ryeVvQWpCgwbTQrh
    Prefix to Postfix Conversion,09 · Stacks & Queues,Medium,https://takeuforward.org/plus/dsa/problems/prefix-to-postfix-conversion,Prefix / Infix / PostFix Conversion Problems,Lecture / Reference: https://youtu.be/4pIc9UBHJtk?si=0pWtyDC1GhbiYP3P
    Postfix to Prefix Conversion,09 · Stacks & Queues,Medium,https://takeuforward.org/plus/dsa/problems/postfix-to-prefix-conversion,Prefix / Infix / PostFix Conversion Problems,Lecture / Reference: https://youtu.be/4pIc9UBHJtk?si=0pWtyDC1GhbiYP3P
    Postfix to Infix,09 · Stacks & Queues,Easy,https://www.hackerrank.com/contests/ds-day-10/challenges/ques-14-d10/problem,Prefix / Infix / PostFix Conversion Problems,Lecture / Reference: https://youtu.be/4pIc9UBHJtk?si=0pWtyDC1GhbiYP3P
    Convert Infix To Prefix Notation,09 · Stacks & Queues,Medium,https://takeuforward.org/plus/dsa/problems/infix-to-postfix-conversion,Prefix / Infix / PostFix Conversion Problems,Lecture / Reference: https://youtu.be/4pIc9UBHJtk?si=0pWtyDC1GhbiYP3P
    Next Greater Element,09 · Stacks & Queues,Easy,https://leetcode.com/problems/next-greater-element-i,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/e7XQLtOQM3I?si=QdcHpTtx6gAHsext
    Next Greater Element 2,09 · Stacks & Queues,Medium,https://leetcode.com/problems/next-greater-element-ii,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/7PrncD7v9YQ?si=UkBc7eVy9HGlBpeW
    Next Smaller Element,09 · Stacks & Queues,Easy,https://www.interviewbit.com/problems/nearest-smaller-element,Monotonic Stack/Queue Problems [VVV. Imp],
    Number of NGEs to the right,09 · Stacks & Queues,Medium,https://takeuforward.org/plus/dsa/problems/number-of-greater-elements-to-the-right,Monotonic Stack/Queue Problems [VVV. Imp],
    Trapping Rainwater,09 · Stacks & Queues,Hard,https://leetcode.com/problems/trapping-rain-water,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/1_5VuquLbXg?si=NFG6df318_6OtGvg
    Sum of subarray minimum,09 · Stacks & Queues,Medium,https://leetcode.com/problems/sum-of-subarray-minimums,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/v0e8p9JCgRc?si=XAU7ekECgS5nboRw
    Asteroid Collision,09 · Stacks & Queues,Medium,https://leetcode.com/problems/asteroid-collision,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/_eYGqw_VDR4?si=YyxibcHq800RqgIQ
    Sum of subarray ranges,09 · Stacks & Queues,Medium,https://leetcode.com/problems/sum-of-subarray-ranges,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/gIrMptNPf5M?si=Q_GHuBvzZVs27X_U
    Remove k Digits,09 · Stacks & Queues,Medium,https://leetcode.com/problems/remove-k-digits,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/jmbuRzYPGrg?si=WN387gwQ7aXWkUao
    Largest rectangle in a histogram,09 · Stacks & Queues,Hard,https://leetcode.com/problems/largest-rectangle-in-histogram,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/Bzat9vgD0fs?si=DiBlLejXcr6EJoyB
    Maximal Rectangles,09 · Stacks & Queues,Hard,https://leetcode.com/problems/maximal-rectangle,Monotonic Stack/Queue Problems [VVV. Imp],Lecture / Reference: https://youtu.be/ttVu6G7Ayik?si=RhyeKepNwjRUYp7A
    Sliding Window maximum,09 · Stacks & Queues,Hard,https://leetcode.com/problems/sliding-window-maximum,Implementation Problems,Lecture / Reference: https://youtu.be/NwBvene4Imo?si=eU1PY-bcQfk5wdog
    Stock span problem,09 · Stacks & Queues,Medium,https://leetcode.com/problems/online-stock-span,Implementation Problems,Lecture / Reference: https://youtu.be/eay-zoSRkVc?si=deNNe5i38BOAntha
    The Celebrity Problem,09 · Stacks & Queues,Medium,https://takeuforward.org/plus/dsa/problems/word-break,Implementation Problems,Lecture / Reference: https://youtu.be/cEadsbTeze4?si=olXYfOs7l-SEn2zl
    LRU cache (IMPORTANT),09 · Stacks & Queues,Medium,https://leetcode.com/problems/lru-cache,Implementation Problems,Lecture / Reference: https://youtu.be/z9bJUPxzFOw?si=IUo_d35rXBD0CBAF
    LFU cache,09 · Stacks & Queues,Hard,https://leetcode.com/problems/lfu-cache,Implementation Problems,Lecture / Reference: https://www.youtube.com/watch?v=0PSB9y8ehbk&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=79
    Longest Substring Without Repeating Characters,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/longest-substring-without-repeating-characters,Medium Problems,Lecture / Reference: https://youtu.be/-zSxTJkcdAo?si=I2zfR-vlDMg0zU9z
    Max Consecutive Ones III,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/max-consecutive-ones-iii,Medium Problems,Lecture / Reference: https://youtu.be/3E4JBHSLpYk?si=SoOW64pP6otEKxBw
    Fruit Into Baskets,10 · Sliding Window & Two Pointers,Medium,https://takeuforward.org/plus/dsa/problems/fruit-into-baskets,Medium Problems,Lecture / Reference: https://youtu.be/e3bs0uA1NhQ?si=gR8pO62u-nJeFAXk
    longest repeating character replacement,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/longest-repeating-character-replacement,Medium Problems,Lecture / Reference: https://youtu.be/_eNhaDCr6P0?si=pBWcEjozF5poom0p
    Binary subarray with sum,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/binary-subarrays-with-sum,Medium Problems,Lecture / Reference: https://youtu.be/XnMdNUkX6VM?si=Nyt8EveeLUg8lmty
    Count number of nice subarrays,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/count-number-of-nice-subarrays,Medium Problems,Lecture / Reference: https://youtu.be/j_QOv9OT9Og?si=Oq5-5hyFkzVSOZpP
    Number of substring containing all three characters,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/number-of-substrings-containing-all-three-characters,Medium Problems,Lecture / Reference: https://youtu.be/xtqN4qlgr8s?si=kuaLHVOLXhh5Z2tW
    Maximum point you can obtain from cards,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/maximum-points-you-can-obtain-from-cards,Medium Problems,Lecture / Reference: https://youtu.be/pBWCOCS636U?si=-X64rY67noxvOwrG
    Longest Substring with At Most K Distinct Characters,10 · Sliding Window & Two Pointers,Medium,https://leetcode.com/problems/longest-substring-with-at-most-k-distinct-characters,Hard Problems,Lecture / Reference: https://youtu.be/teM9ZsVRQyc?si=Kh0_u6aCkkBU3Q33
    Subarray with k different integers,10 · Sliding Window & Two Pointers,Hard,https://leetcode.com/problems/subarrays-with-k-different-integers,Hard Problems,Lecture / Reference: https://youtu.be/7wYGbV_LsX4?si=KWa48RgLDCvdNqRb
    Minimum Window Substring,10 · Sliding Window & Two Pointers,Hard,https://leetcode.com/problems/minimum-window-substring,Hard Problems,Lecture / Reference: https://youtu.be/WJaij9ffOIY?si=-xnsWIH84zWU0ICd
    Minimum Window Subsequence,10 · Sliding Window & Two Pointers,Hard,https://leetcode.com/problems/minimum-window-subsequence,Hard Problems,
    Introduction to Priority Queues using Binary Heaps,11 · Heaps,Easy,https://takeuforward.org/data-structure/introduction-to-priority-queues-using-binary-heaps,Learning,
    Min Heap and Max Heap Implementation,11 · Heaps,Medium,https://takeuforward.org/plus/dsa/problems/implement-min-heap,Learning,
    Check if an array represents a min-heap or not,11 · Heaps,Easy,https://takeuforward.org/plus/dsa/problems/check-if-an-array-represents-a-min-heap-,Learning,
    Convert min Heap to max Heap,11 · Heaps,Medium,https://takeuforward.org/plus/dsa/problems/convert-min-heap-to-max-heap,Learning,
    Kth largest element in an array [use priority queue],11 · Heaps,Medium,https://leetcode.com/problems/kth-largest-element-in-an-array,Medium Problems,
    Kth smallest element in an array [use priority queue],11 · Heaps,Medium,https://takeuforward.org/data-structure/kth-largest-smallest-element-in-an-array/,Medium Problems,
    Sort K sorted array,11 · Heaps,Hard,https://leetcode.com/problems/merge-k-sorted-lists,Medium Problems,
    Merge M sorted Lists,11 · Heaps,Hard,https://leetcode.com/problems/merge-k-sorted-lists,Medium Problems,
    Replace each array element by its corresponding rank,11 · Heaps,Medium,https://takeuforward.org/data-structure/replace-elements-by-its-rank-in-the-array/,Medium Problems,
    Task Scheduler,11 · Heaps,Medium,https://leetcode.com/problems/task-scheduler,Medium Problems,
    Hands of Straights,11 · Heaps,Medium,https://leetcode.com/problems/hand-of-straights,Medium Problems,
    Design twitter,11 · Heaps,Medium,https://leetcode.com/problems/design-twitter,Hard Problems,
    Connect `n` ropes with minimal cost,11 · Heaps,Medium,https://takeuforward.org/plus/dsa/problems/minimum-cost-to-connect-sticks,Hard Problems,
    Kth largest element in a stream of running integers,11 · Heaps,Easy,https://leetcode.com/problems/kth-largest-element-in-a-stream,Hard Problems,
    Maximum Sum Combination,11 · Heaps,Medium,https://www.interviewbit.com/problems/maximum-sum-combinations,Hard Problems,
    Find Median from Data Stream,11 · Heaps,Hard,https://leetcode.com/problems/find-median-from-data-stream,Hard Problems,
    K most frequent elements,11 · Heaps,Medium,https://leetcode.com/problems/top-k-frequent-elements,Hard Problems,
    Assign Cookies,12 · Greedy Algorithms,Easy,https://leetcode.com/problems/assign-cookies,Easy Problems,Lecture / Reference: https://youtu.be/DIX2p7vb9co?si=GofAIDimue-Av0Fi
    Fractional Knapsack Problem,12 · Greedy Algorithms,Medium,https://takeuforward.org/plus/dsa/problems/fractional-knapsack,Easy Problems,Lecture / Reference: https://youtu.be/1ibsQrnuEEg?si=8R2By3wpHo0zZVHE
    Greedy algorithm to find minimum number of coins,12 · Greedy Algorithms,Easy,https://takeuforward.org/plus/dsa/problems/minimum-coins,Easy Problems,Lecture / Reference: https://www.youtube.com/watch?v=mVg9CfJvayM&list=PLgUwDviBIf0p4ozDR_kJJkONnb1wdx2Ma&index=48
    Lemonade Change,12 · Greedy Algorithms,Easy,https://leetcode.com/problems/lemonade-change,Easy Problems,Lecture / Reference: https://youtu.be/n_tmibEhO6Q?si=q1NW8MfPy0QU6fIl
    Valid Paranthesis Checker,12 · Greedy Algorithms,Medium,https://leetcode.com/problems/valid-parenthesis-string,Easy Problems,Lecture / Reference: https://youtu.be/cHT6sG_hUZI?si=XRHeyh7jOaLaTy3g
    N meetings in one room,12 · Greedy Algorithms,Easy,https://takeuforward.org/plus/dsa/problems/n-meetings-in-one-room,Medium/Hard,Lecture / Reference: https://youtu.be/mKfhTotEguk?si=2RELeq18mpmIIN3Q
    Jump Game,12 · Greedy Algorithms,Medium,https://leetcode.com/problems/jump-game,Medium/Hard,Lecture / Reference: https://youtu.be/tZAa_jJ3SwQ?si=voKd7n9VTLDRRNzJ
    Jump Game 2,12 · Greedy Algorithms,Medium,https://leetcode.com/problems/jump-game-ii,Medium/Hard,Lecture / Reference: https://youtu.be/7SBVnw7GSTk?si=9uUouBELh9K3m2jZ
    Minimum number of platforms required for a railway,12 · Greedy Algorithms,Medium,https://takeuforward.org/plus/dsa/problems/minimum-number-of-platforms-required-for-a-railway,Medium/Hard,Lecture / Reference: https://youtu.be/AsGzwR_FWok?si=165acXU_dtqOHuo9
    Job sequencing Problem,12 · Greedy Algorithms,Medium,https://takeuforward.org/plus/dsa/problems/job-sequencing-problem,Medium/Hard,Lecture / Reference: https://youtu.be/QbwltemZbRg?si=wvcemJ5BLPlTRmkG
    Candy,12 · Greedy Algorithms,Hard,https://leetcode.com/problems/candy,Medium/Hard,Lecture / Reference: https://youtu.be/IIqVFvKE6RY?si=EjmuXZJNLQLUkEd7
    Program for Shortest Job First (or SJF) CPU Scheduling,12 · Greedy Algorithms,Medium,https://takeuforward.org/plus/dsa/problems/shortest-job-first,Medium/Hard,Lecture / Reference: https://youtu.be/3-QbX1iDbXs?si=IH8QZUblr01F7UoQ
    Program for Least Recently Used (LRU) Page Replacement Algorithm,12 · Greedy Algorithms,Easy,https://takeuforward.org/plus/dsa/problems/lru-cache,Medium/Hard,
    Insert Interval,12 · Greedy Algorithms,Medium,https://leetcode.com/problems/insert-interval,Medium/Hard,Lecture / Reference: https://youtu.be/xxRE-46OCC8?si=a7aPuIw16zDx2lAa
    Merge Intervals,12 · Greedy Algorithms,Medium,https://leetcode.com/problems/merge-intervals,Medium/Hard,Lecture / Reference: https://www.youtube.com/watch?v=2JzRBPFYbKE&list=PLgUwDviBIf0rPG3Ictpu74YWBQ1CaBkm2&index=6
    Non-overlapping Intervals,12 · Greedy Algorithms,Medium,https://leetcode.com/problems/non-overlapping-intervals,Medium/Hard,Lecture / Reference: https://youtu.be/HDHQ8lAWakY?si=JVtLqboGdpUTOVjf
    Introduction to Trees,13 · Binary Trees,Easy,https://takeuforward.org/binary-tree/introduction-to-trees/,Traversals,Lecture / Reference: https://youtu.be/_ANrF3FJm7I
    Binary Tree Representation in C++,13 · Binary Trees,Easy,https://takeuforward.org/binary-tree/binary-tree-representation-in-c/,Traversals,Lecture / Reference: https://youtu.be/ctCpP0RFDFc
    Binary Tree Representation in Java,13 · Binary Trees,Easy,https://takeuforward.org/binary-tree/binary-tree-representation-in-java/,Traversals,Lecture / Reference: https://youtu.be/hyLyW7rP24I
    Binary Tree Traversals in Binary Tree,13 · Binary Trees,Easy,https://takeuforward.org/binary-tree/binary-tree-traversal-inorder-preorder-postorder/,Traversals,Lecture / Reference: https://youtu.be/jmy0LaGET1I
    Preorder Traversal of Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-preorder-traversal,Traversals,Lecture / Reference: https://youtu.be/RlUu72JrOCQ
    Inorder Traversal of Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-inorder-traversal,Traversals,Lecture / Reference: https://youtu.be/Z_NEgBgbRVI
    Post-order Traversal of Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-postorder-traversal,Traversals,Lecture / Reference: https://youtu.be/COQOU6klsBg
    Level order Traversal / Level order traversal in spiral form,13 · Binary Trees,Medium,https://leetcode.com/problems/binary-tree-level-order-traversal,Traversals,Lecture / Reference: https://youtu.be/EoAsWbO7sqg
    Iterative Preorder Traversal of Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-preorder-traversal,Traversals,Lecture / Reference: https://youtu.be/Bfqd8BsPVuw
    Iterative Inorder Traversal of Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-inorder-traversal,Traversals,Lecture / Reference: https://youtu.be/lxTGsVXjwvM
    Post-order Traversal of Binary Tree using 2 stack,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-postorder-traversal,Traversals,Lecture / Reference: https://youtu.be/2YBhNLodD8Q
    Post-order Traversal of Binary Tree using 1 stack,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-postorder-traversal,Traversals,Lecture / Reference: https://youtu.be/NzIGLLwZBS8
    "Preorder, Inorder, and Postorder Traversal in one Traversal",13 · Binary Trees,Medium,"https://takeuforward.org/plus/dsa/problems/pre,-post,-inorder-in-one-traversal",Traversals,Lecture / Reference: https://youtu.be/ySp2epYvgTE
    Height of a Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/maximum-depth-of-binary-tree,Medium Problems,Lecture / Reference: https://youtu.be/eD3tmO66aBA
    Check if the Binary tree is height-balanced or not,13 · Binary Trees,Easy,https://leetcode.com/problems/balanced-binary-tree,Medium Problems,Lecture / Reference: https://youtu.be/Yt50Jfbd8Po
    Diameter of Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/diameter-of-binary-tree,Medium Problems,Lecture / Reference: https://youtu.be/Rezetez59Nk
    Maximum path sum,13 · Binary Trees,Hard,https://leetcode.com/problems/binary-tree-maximum-path-sum,Medium Problems,Lecture / Reference: https://youtu.be/WszrfSwMz58
    Check if two trees are identical or not,13 · Binary Trees,Easy,https://leetcode.com/problems/same-tree,Medium Problems,Lecture / Reference: https://youtu.be/BhuvF_-PWS0
    Zig Zag Traversal of Binary Tree,13 · Binary Trees,Medium,https://leetcode.com/problems/binary-tree-zigzag-level-order-traversal,Medium Problems,Lecture / Reference: https://youtu.be/3OXWEdlIGl4
    Boundary Traversal of Binary Tree,13 · Binary Trees,Medium,https://leetcode.com/problems/boundary-of-binary-tree,Medium Problems,Lecture / Reference: https://youtu.be/0ca1nvR0be4
    Vertical Order Traversal of Binary Tree,13 · Binary Trees,Hard,https://leetcode.com/problems/vertical-order-traversal-of-a-binary-tree,Medium Problems,Lecture / Reference: https://youtu.be/q_a6lpbKJdw
    Top View of Binary Tree,13 · Binary Trees,Medium,https://takeuforward.org/plus/dsa/problems/top-view-of-bt,Medium Problems,Lecture / Reference: https://youtu.be/Et9OCDNvJ78
    Bottom View of Binary Tree,13 · Binary Trees,Medium,https://takeuforward.org/plus/dsa/problems/bottom-view-of-bt,Medium Problems,Lecture / Reference: https://youtu.be/0FtVY6I4pB8
    Right/Left View of Binary Tree,13 · Binary Trees,Medium,https://leetcode.com/problems/binary-tree-right-side-view,Medium Problems,Lecture / Reference: https://youtu.be/KV4mRzTjlAk
    Symmetric Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/symmetric-tree,Medium Problems,Lecture / Reference: https://youtu.be/nKggiEpBE
    Root to Node Path in Binary Tree,13 · Binary Trees,Medium,https://takeuforward.org/plus/dsa/problems/print-root-to-note-path-in-bt,Hard Problems,Lecture / Reference: https://youtu.be/fmflMqVOC7k
    LCA in Binary Tree,13 · Binary Trees,Medium,https://leetcode.com/problems/lowest-common-ancestor-of-a-binary-tree,Hard Problems,Lecture / Reference: https://youtu.be/_-QHfMDde90
    Maximum width of a Binary Tree,13 · Binary Trees,Medium,https://leetcode.com/problems/maximum-width-of-binary-tree,Hard Problems,Lecture / Reference: https://youtu.be/ZbybYvcVLks
    Check for Children Sum Property,13 · Binary Trees,Medium,https://takeuforward.org/plus/dsa/problems/children-sum-property-in-binary-tree,Hard Problems,Lecture / Reference: https://youtu.be/fnmisPM6cVo
    Print all the Nodes at a distance of K in a Binary Tree,13 · Binary Trees,Medium,https://leetcode.com/problems/all-nodes-distance-k-in-binary-tree,Hard Problems,Lecture / Reference: https://youtu.be/i9ORlEy6EsI
    Minimum time taken to BURN the Binary Tree from a Node,13 · Binary Trees,Hard,https://takeuforward.org/plus/dsa/problems/minimum-time-taken-to-burn-the-bt-from-a-given-node,Hard Problems,Lecture / Reference: https://youtu.be/2r5wLmQfD6g
    Count total Nodes in a COMPLETE Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/count-complete-tree-nodes,Hard Problems,Lecture / Reference: https://youtu.be/u-yWemKGWO0
    Requirements needed to construct a Unique Binary Tree | Theory,13 · Binary Trees,Easy,https://takeuforward.org/plus/dsa/problems/requirements-needed-to-construct-a-unique-bt,Hard Problems,Lecture / Reference: https://youtu.be/9GMECGQgWrQ
    Construct Binary Tree from inorder and preorder,13 · Binary Trees,Medium,https://leetcode.com/problems/construct-binary-tree-from-preorder-and-inorder-traversal,Hard Problems,Lecture / Reference: https://youtu.be/aZNaLrVebKQ
    Construct the Binary Tree from Postorder and Inorder Traversal,13 · Binary Trees,Medium,https://leetcode.com/problems/construct-binary-tree-from-inorder-and-postorder-traversal,Hard Problems,Lecture / Reference: https://youtu.be/LgLRTaEMRVc
    Serialize and deserialize Binary Tree,13 · Binary Trees,Hard,https://leetcode.com/problems/serialize-and-deserialize-binary-tree,Hard Problems,Lecture / Reference: https://youtu.be/-YbXySKJsX8
    Morris Preorder Traversal of a Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-inorder-traversal,Hard Problems,Lecture / Reference: https://youtu.be/80Zug6D1_r4
    Morris Inorder Traversal of a Binary Tree,13 · Binary Trees,Easy,https://leetcode.com/problems/binary-tree-inorder-traversal,Hard Problems,Lecture / Reference: https://youtu.be/80Zug6D1_r4
    Flatten Binary Tree to LinkedList,13 · Binary Trees,Medium,https://leetcode.com/problems/flatten-binary-tree-to-linked-list,Hard Problems,Lecture / Reference: https://youtu.be/sWf7k1x9XR4
    Introduction to Binary Search Tree,14 · Binary Search Trees,Easy,https://takeuforward.org/binary-search-tree/introduction-to-binary-search-trees/,Concepts,Lecture / Reference: https://youtu.be/p7-9UvDQZ3w
    Search in a Binary Search Tree,14 · Binary Search Trees,Easy,https://leetcode.com/problems/search-in-a-binary-search-tree,Concepts,Lecture / Reference: https://youtu.be/KcNt6v_56cc
    Find Min/Max in BST,14 · Binary Search Trees,Easy,https://www.hackerrank.com/contests/17cs1102/challenges/9a-implement-binary-search-tree,"Concepts, Basic",
    Ceil in a Binary Search Tree,14 · Binary Search Trees,Medium,https://takeuforward.org/plus/dsa/problems/floor-and-ceil-in-a-bst,Practice Problems,Lecture / Reference: https://youtu.be/KSsk8AhdOZA
    Floor in a Binary Search Tree,14 · Binary Search Trees,Medium,https://takeuforward.org/plus/dsa/problems/floor-and-ceil-in-a-bst,Practice Problems,Lecture / Reference: https://youtu.be/xm_W1ub-K-w
    Insert a given Node in Binary Search Tree,14 · Binary Search Trees,Medium,https://leetcode.com/problems/insert-into-a-binary-search-tree,Practice Problems,Lecture / Reference: https://youtu.be/FiFiNvM29ps
    Delete a Node in Binary Search Tree,14 · Binary Search Trees,Medium,https://leetcode.com/problems/delete-node-in-a-bst,Practice Problems,Lecture / Reference: https://youtu.be/kouxiP_H5WE
    Find K-th smallest/largest element in BST,14 · Binary Search Trees,Medium,https://leetcode.com/problems/kth-smallest-element-in-a-bst,Practice Problems,Lecture / Reference: https://youtu.be/9TJYWh0adfk
    Check if a tree is a BST or BT,14 · Binary Search Trees,Medium,https://leetcode.com/problems/validate-binary-search-tree,Practice Problems,Lecture / Reference: https://youtu.be/f-sj7I5oXEI
    LCA in Binary Search Tree,14 · Binary Search Trees,Medium,https://leetcode.com/problems/lowest-common-ancestor-of-a-binary-search-tree,Practice Problems,Lecture / Reference: https://youtu.be/cX_kPV_foZc
    Construct a BST from a preorder traversal,14 · Binary Search Trees,Medium,https://leetcode.com/problems/construct-binary-search-tree-from-preorder-traversal,Practice Problems,Lecture / Reference: https://youtu.be/UmJT3j26t1I
    Inorder Successor/Predecessor in BST,14 · Binary Search Trees,Medium,https://leetcode.com/problems/inorder-successor-in-bst,Practice Problems,Lecture / Reference: https://youtu.be/SXKAD2svfmI
    Merge 2 BST's,14 · Binary Search Trees,Medium,https://leetcode.com/problems/binary-search-tree-iterator,Practice Problems,Lecture / Reference: https://youtu.be/D2jMcmxU4bs
    Two Sum In BST | Check if there exists a pair with Sum K,14 · Binary Search Trees,Easy,https://leetcode.com/problems/two-sum-iv-input-is-a-bst,Practice Problems,Lecture / Reference: https://youtu.be/ssL3sHwPeb4
    Recover BST | Correct BST with two nodes swapped,14 · Binary Search Trees,Medium,https://leetcode.com/problems/recover-binary-search-tree,Practice Problems,Lecture / Reference: https://youtu.be/ZWGW7FminDM
    Largest BST in Binary Tree,14 · Binary Search Trees,Medium,https://takeuforward.org/plus/dsa/problems/largest-bst-in-binary-tree,Practice Problems,Lecture / Reference: https://youtu.be/X0oXMdtUDwo
    Graph and Types,15 · Graphs,Easy,https://takeuforward.org/graph/introduction-to-graph/,Learning,Lecture / Reference: https://youtu.be/M3_pLsDdeuU
    Graph Representation | C++,15 · Graphs,Easy,https://takeuforward.org/graph/graph-representation-in-c/,Learning,Lecture / Reference: https://youtu.be/3oI-34aPMWM
    Graph Representation | Java,15 · Graphs,Easy,https://www.hackerrank.com/contests/vit-bhopal/challenges/adjacency-list-representation-1/problem,Learning,Lecture / Reference: https://youtu.be/3oI-34aPMWM
    Connected Components | Logic Explanation,15 · Graphs,Medium,https://leetcode.com/problems/number-of-connected-components-in-an-undirected-graph,Learning,Lecture / Reference: https://youtu.be/lea-Wl_uWXY
    BFS,15 · Graphs,Easy,https://takeuforward.org/plus/dsa/problems/traversal-techniques,Learning,Lecture / Reference: https://youtu.be/-tgVpUgsQ5k
    DFS,15 · Graphs,Easy,https://takeuforward.org/plus/dsa/problems/traversal-techniques,Learning,Lecture / Reference: https://youtu.be/Qzf1a--rhp8
    Number of provinces (leetcode),15 · Graphs,Medium,https://leetcode.com/problems/number-of-provinces,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/ACzkVtewUYA
    Connected Components Problem in Matrix,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/connected-components,Problems on BFS/DFS,
    Rotten Oranges,15 · Graphs,Medium,https://leetcode.com/problems/rotting-oranges,Problems on BFS/DFS,Lecture / Reference: https://www.youtube.com/watch?v=yf3oUhkvqA0
    Flood fill,15 · Graphs,Easy,https://leetcode.com/problems/flood-fill,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/C-2_uSRli8o
    Cycle Detection in unirected Graph (bfs),15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/detect-a-cycle-in-an-undirected-graph,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/BPlrALf1LDU
    Cycle Detection in undirected Graph (dfs),15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/detect-a-cycle-in-an-undirected-graph,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/zQ3zgFypzX4
    0/1 Matrix (Bfs Problem),15 · Graphs,Medium,https://leetcode.com/problems/01-matrix,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/edXdVwkYHF8
    Surrounded Regions (dfs),15 · Graphs,Medium,https://leetcode.com/problems/surrounded-regions,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/BtdgAys4yMk
    Number of Enclaves [flood fill implementation - multisource],15 · Graphs,Medium,https://leetcode.com/problems/number-of-enclaves,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/rxKcepXQgU4
    Word ladder - 1,15 · Graphs,Hard,https://leetcode.com/problems/word-ladder,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/tRPda0rcf8E
    Word ladder - 2,15 · Graphs,Hard,https://leetcode.com/problems/word-ladder-ii,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/tRPda0rcf8E
    Number of Distinct Islands [dfs multisource],15 · Graphs,Hard,https://leetcode.com/problems/number-of-distinct-islands-ii,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/muncqlKJrH0
    Bipartite Graph (DFS),15 · Graphs,Medium,https://leetcode.com/problems/is-graph-bipartite,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/KG5YFfR0j8A
    Cycle Detection in Directed Graph (DFS),15 · Graphs,Medium,https://leetcode.com/problems/course-schedule-ii,Problems on BFS/DFS,Lecture / Reference: https://youtu.be/9twcmtQj4DU
    Topo Sort,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/topological-sort-or-kahns-algorithm,Topo Sort and Problems,Lecture / Reference: https://youtu.be/5lZ0iJMrUMk
    Kahn's Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/topological-sort-or-kahns-algorithm,Topo Sort and Problems,Lecture / Reference: https://youtu.be/73sneFXuTEg
    Cycle Detection in Directed Graph (BFS),15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/detect-a-cycle-in-a-directed-graph,Topo Sort and Problems,Lecture / Reference: https://youtu.be/iTBaI90lpDQ
    Course Schedule - I,15 · Graphs,Medium,https://leetcode.com/problems/course-schedule,Topo Sort and Problems,Lecture / Reference: https://youtu.be/WAOfKpxYHR8
    Course Schedule - II,15 · Graphs,Medium,https://leetcode.com/problems/course-schedule-ii,Topo Sort and Problems,Lecture / Reference: https://youtu.be/WAOfKpxYHR8
    Find eventual safe states,15 · Graphs,Medium,https://leetcode.com/problems/find-eventual-safe-states,Topo Sort and Problems,Lecture / Reference: https://youtu.be/2gtg3VsDGyc
    Alien dictionary,15 · Graphs,Hard,https://leetcode.com/problems/alien-dictionary,Topo Sort and Problems,Lecture / Reference: https://youtu.be/U3N_je7tWAs
    Shortest Path in UG with unit weights,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/shortest-path-in-undirected-graph-with-unit-weights,Shortest Path Algorithms and Problems,Lecture / Reference: https://www.youtube.com/watch?v=C4gxoTaI71U&list=PLgUwDviBIf0oE3gA41TKO2H5bHpPd7fzn&index=28
    Shortest Path in DAG,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/shortest-path-in-dag,Shortest Path Algorithms and Problems,Lecture / Reference: https://www.youtube.com/watch?v=ZUFQfFaU-8U&list=PLgUwDviBIf0oE3gA41TKO2H5bHpPd7fzn&index=27
    Djisktra's Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/dijkstra's-algorithm,Shortest Path Algorithms and Problems,Lecture / Reference: https://www.youtube.com/watch?v=rp1SMw7HSO8&list=PLgUwDviBIf0oE3gA41TKO2H5bHpPd7fzn&index=35
    Why priority Queue is used in Djisktra's Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/dijkstra's-algorithm,Shortest Path Algorithms and Problems,Lecture / Reference: https://www.youtube.com/watch?v=rp1SMw7HSO8&list=PLgUwDviBIf0oE3gA41TKO2H5bHpPd7fzn&index=35
    Shortest path in a binary maze,15 · Graphs,Medium,https://leetcode.com/problems/shortest-path-in-binary-matrix,Shortest Path Algorithms and Problems,Lecture / Reference: https://www.youtube.com/watch?v=U5Mw4eyUmw4&list=PLgUwDviBIf0oE3gA41TKO2H5bHpPd7fzn&index=36
    Path with minimum effort,15 · Graphs,Medium,https://leetcode.com/problems/path-with-minimum-effort,Shortest Path Algorithms and Problems,Lecture / Reference: https://youtu.be/0ytpZyiZFhA
    Cheapest flights within k stops,15 · Graphs,Medium,https://leetcode.com/problems/cheapest-flights-within-k-stops,Shortest Path Algorithms and Problems,Lecture / Reference: https://youtu.be/9XybHVqTHcQ
    Network Delay time,15 · Graphs,Medium,https://leetcode.com/problems/network-delay-time,Shortest Path Algorithms and Problems,
    Number of ways to arrive at destination,15 · Graphs,Medium,https://leetcode.com/problems/number-of-ways-to-arrive-at-destination,Shortest Path Algorithms and Problems,Lecture / Reference: https://youtu.be/_-0mx0SmYxA
    Minimum steps to reach end from start by performing multiplication and mod operations with array elements,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/minimum-multiplications-to-reach-end,Shortest Path Algorithms and Problems,Lecture / Reference: https://www.youtube.com/watch?v=_BvEJ3VIDWw&list=PLgUwDviBIf0oE3gA41TKO2H5bHpPd7fzn&index=39
    Bellman Ford Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/bellman-ford-algorithm,Shortest Path Algorithms and Problems,Lecture / Reference: https://youtu.be/0vVofAhAYjc
    Floyd Warshal Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/floyd-warshall-algorithm,Shortest Path Algorithms and Problems,Lecture / Reference: https://youtu.be/YbY8cVwWAvw
    Find the city with the smallest number of neighbors in a threshold distance,15 · Graphs,Medium,https://leetcode.com/problems/find-the-city-with-the-smallest-number-of-neighbors-at-a-threshold-distance,Shortest Path Algorithms and Problems,Lecture / Reference: https://youtu.be/9XybHVqTHcQ
    Minimum Spanning Tree,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/find-the-mst-weight,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/ZSPjZuZWCME
    Prim's Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/find-the-mst-weight,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/mJcZjjKzeqk
    Disjoint Set [Union by Rank],15 · Graphs,Easy,https://takeuforward.org/plus/dsa/problems/disjoint-set-,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/aBxjDBC4M1U
    Disjoint Set [Union by Size],15 · Graphs,Easy,https://takeuforward.org/plus/dsa/problems/disjoint-set-,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/aBxjDBC4M1U
    Kruskal's Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/find-the-mst-weight,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/DMnDM_sxVig
    Number of operations to make network connected,15 · Graphs,Medium,https://leetcode.com/problems/number-of-operations-to-make-network-connected,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/FYrl7iz9_ZU
    Most stones removed with same rows or columns,15 · Graphs,Medium,https://leetcode.com/problems/most-stones-removed-with-same-row-or-column,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/OwMNX8SPavM
    Accounts merge,15 · Graphs,Medium,https://leetcode.com/problems/accounts-merge,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/FMwpt_aQOGw
    Number of island II,15 · Graphs,Hard,https://leetcode.com/problems/number-of-islands-ii,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/Rn6B-Q4SNyA
    Making a Large Island,15 · Graphs,Hard,https://leetcode.com/problems/making-a-large-island,MinimumSpanningTree/Disjoint Set and Problems,Lecture / Reference: https://youtu.be/lgiz0Oup6gM
    Swim in rising water,15 · Graphs,Hard,https://leetcode.com/problems/swim-in-rising-water,MinimumSpanningTree/Disjoint Set and Problems,
    Bridges in Graph,15 · Graphs,Hard,https://leetcode.com/problems/critical-connections-in-a-network,Other Algorithms,Lecture / Reference: https://youtu.be/qrAub5z8FeA
    Articulation Point,15 · Graphs,Hard,https://takeuforward.org/plus/dsa/problems/articulation-point-in-graph,Other Algorithms,Lecture / Reference: https://youtu.be/j1QDfU21iZk
    Kosaraju's Algorithm,15 · Graphs,Medium,https://takeuforward.org/plus/dsa/problems/kosaraju's-algorithm,Other Algorithms,Lecture / Reference: https://youtu.be/R6uoSjZ2imo
    Dynamic Programming Introduction,16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/introduction-to-dp,Introduction to DP,Lecture / Reference: https://youtu.be/tyB0ztf0DNY
    Climbing Stars,16 · Dynamic Programming,Easy,https://leetcode.com/problems/climbing-stairs,1D DP,Lecture / Reference: https://youtu.be/mLfjzJsN8us
    Frog Jump(DP-3),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/frog-jump,1D DP,Lecture / Reference: https://www.youtube.com/watch?v=EgG3jsGoPvQ
    Frog Jump with k distances(DP-4),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/frog-jump-with-k-distances,1D DP,Lecture / Reference: https://www.youtube.com/watch?v=Kmh3rhyEtB8
    Maximum sum of non-adjacent elements (DP 5),16 · Dynamic Programming,Medium,https://leetcode.com/problems/house-robber,1D DP,Lecture / Reference: https://www.youtube.com/watch?v=GrMBfJNk_NY
    House Robber (DP 6),16 · Dynamic Programming,Medium,https://leetcode.com/problems/house-robber-ii,1D DP,Lecture / Reference: https://www.youtube.com/watch?v=3WaxQMELSkw
    Ninja's Training (DP 7),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/ninja's-training,2D/3D DP and DP on Grids,Lecture / Reference: https://www.youtube.com/watch?v=AE39gJYuRog
    Grid Unique Paths : DP on Grids (DP8),16 · Dynamic Programming,Medium,https://leetcode.com/problems/unique-paths,2D/3D DP and DP on Grids,Lecture / Reference: https://www.youtube.com/watch?v=sdE0A2Oxofw
    Grid Unique Paths 2 (DP 9),16 · Dynamic Programming,Medium,https://leetcode.com/problems/unique-paths-ii,2D/3D DP and DP on Grids,Lecture / Reference: https://www.youtube.com/watch?v=TmhpgXScLyY
    Minimum path sum in Grid (DP 10),16 · Dynamic Programming,Medium,https://leetcode.com/problems/minimum-path-sum,2D/3D DP and DP on Grids,Lecture / Reference: https://www.youtube.com/watch?v=_rgTlyky1uQ
    Minimum path sum in Triangular Grid (DP 11),16 · Dynamic Programming,Medium,https://leetcode.com/problems/triangle,2D/3D DP and DP on Grids,Lecture / Reference: https://www.youtube.com/watch?v=SrP-PiLSYC0
    Minimum/Maximum Falling Path Sum (DP-12),16 · Dynamic Programming,Medium,https://leetcode.com/problems/minimum-falling-path-sum,2D/3D DP and DP on Grids,Lecture / Reference: https://www.youtube.com/watch?v=N_aJ5qQbYA0
    3-d DP : Ninja and his friends (DP-13),16 · Dynamic Programming,Hard,https://takeuforward.org/plus/dsa/problems/ninja-and-his-friends,2D/3D DP and DP on Grids,Lecture / Reference: https://www.youtube.com/watch?v=QGfn7JeXK54
    Subset sum equal to target (DP- 14),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/check-if-there-exists-a-subsequence-with-sum-k,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=fWX9xDmIzRI
    Partition Equal Subset Sum (DP- 15),16 · Dynamic Programming,Medium,https://leetcode.com/problems/partition-equal-subset-sum,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=7win3dcgo3k
    Partition Set Into 2 Subsets With Min Absolute Sum Diff (DP- 16),16 · Dynamic Programming,Hard,https://leetcode.com/problems/partition-array-into-two-arrays-to-minimize-sum-difference,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=GS_OqZb2CWc
    Count Subsets with Sum K (DP - 17),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/count-all-subsequences-with-sum-k,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=ZHyb-A2Mte4
    Count Partitions with Given Difference (DP - 18),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/count-partitions-with-given-difference,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=zoilQD1kYSg
    Assign Cookies,16 · Dynamic Programming,Easy,https://leetcode.com/problems/assign-cookies,DP on Subsequences,Lecture / Reference: https://youtu.be/DIX2p7vb9co?si=6G7JzMZ2TSP_LWSG
    Minimum Coins (DP - 20),16 · Dynamic Programming,Medium,https://leetcode.com/problems/coin-change,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=myPeWb3Y68A
    Target Sum (DP - 21),16 · Dynamic Programming,Medium,https://leetcode.com/problems/target-sum,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=b3GD8263-PQ
    Coin Change 2 (DP - 22),16 · Dynamic Programming,Medium,https://leetcode.com/problems/coin-change-ii,DP on Subsequences,Lecture / Reference: https://www.youtube.com/watch?v=HgyouUi11zk
    Unbounded Knapsack (DP - 23),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/unbounded-knapsack,DP on Subsequences,Lecture / Reference: https://youtu.be/OgvOZ6OrJoY
    Rod Cutting Problem | (DP - 24),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/minimum-cost-to-connect-sticks,DP on Subsequences,Lecture / Reference: https://youtu.be/mO8XpGoJwuo
    Longest Common Subsequence | (DP - 25),16 · Dynamic Programming,Medium,https://leetcode.com/problems/longest-common-subsequence,DP on Strings,Lecture / Reference: https://youtu.be/NPZn9jBrX8U
    Print Longest Common Subsequence | (DP - 26),16 · Dynamic Programming,Hard,https://takeuforward.org/plus/dsa/problems/longest-common-subsequence,DP on Strings,Lecture / Reference: https://youtu.be/-zI4mrF2Pb4
    Longest Common Substring | (DP - 27),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/longest-common-substring,DP on Strings,Lecture / Reference: https://youtu.be/_wP9mWNPL5w
    Longest Palindromic Subsequence | (DP-28),16 · Dynamic Programming,Medium,https://leetcode.com/problems/longest-palindromic-subsequence,DP on Strings,Lecture / Reference: https://youtu.be/6i_T5kkfv4A
    Minimum insertions to make string palindrome | DP-29,16 · Dynamic Programming,Hard,https://leetcode.com/problems/minimum-insertion-steps-to-make-a-string-palindrome,DP on Strings,Lecture / Reference: https://www.youtube.com/watch?v=xPBLEj41rFU
    Minimum Insertions/Deletions to Convert String | (DP- 30),16 · Dynamic Programming,Medium,https://leetcode.com/problems/delete-operation-for-two-strings,DP on Strings,Lecture / Reference: https://www.youtube.com/watch?v=yMnH0jrir0Q
    Shortest Common Supersequence | (DP - 31),16 · Dynamic Programming,Hard,https://leetcode.com/problems/shortest-common-supersequence,DP on Strings,Lecture / Reference: https://youtu.be/xElxAuBcvsU
    Distinct Subsequences| (DP-32),16 · Dynamic Programming,Hard,https://leetcode.com/problems/distinct-subsequences,DP on Strings,Lecture / Reference: https://youtu.be/nVG7eTiD2bY
    Edit Distance | (DP-33),16 · Dynamic Programming,Medium,https://leetcode.com/problems/edit-distance,DP on Strings,Lecture / Reference: https://youtu.be/fJaKO8FbDdo
    Wildcard Matching | (DP-34),16 · Dynamic Programming,Hard,https://leetcode.com/problems/wildcard-matching,DP on Strings,Lecture / Reference: https://youtu.be/ZmlQ3vgAOMo
    Best Time to Buy and Sell Stock |(DP-35),16 · Dynamic Programming,Easy,https://leetcode.com/problems/best-time-to-buy-and-sell-stock,DP on Stocks,Lecture / Reference: https://youtu.be/excAOvwF_Wk
    Buy and Sell Stock - II|(DP-36),16 · Dynamic Programming,Medium,https://leetcode.com/problems/best-time-to-buy-and-sell-stock-ii,DP on Stocks,Lecture / Reference: https://youtu.be/nGJmxkUJQGs
    Buy and Sell Stocks III|(DP-37),16 · Dynamic Programming,Hard,https://leetcode.com/problems/best-time-to-buy-and-sell-stock-iii,DP on Stocks,Lecture / Reference: https://youtu.be/-uQGzhYj8BQ
    Buy and Stock Sell IV |(DP-38),16 · Dynamic Programming,Hard,https://leetcode.com/problems/best-time-to-buy-and-sell-stock-iv,DP on Stocks,Lecture / Reference: https://youtu.be/IV1dHbk5CDc
    Buy and Sell Stocks With Cooldown|(DP-39),16 · Dynamic Programming,Medium,https://leetcode.com/problems/best-time-to-buy-and-sell-stock-with-cooldown,DP on Stocks,Lecture / Reference: https://youtu.be/IGIe46xw3YY
    Buy and Sell Stocks With Transaction Fee|(DP-40),16 · Dynamic Programming,Medium,https://leetcode.com/problems/best-time-to-buy-and-sell-stock-with-transaction-fee,DP on Stocks,Lecture / Reference: https://youtu.be/k4eK-vEmnKg
    Longest Increasing Subsequence |(DP-41),16 · Dynamic Programming,Medium,https://leetcode.com/problems/longest-increasing-subsequence,DP on LIS,Lecture / Reference: https://youtu.be/ekcwMsSIzVc
    Printing Longest Increasing Subsequence|(DP-42),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/print-longest-increasing-subsequence,DP on LIS,Lecture / Reference: https://youtu.be/IFfYfonAFGc
    Longest Increasing Subsequence |(DP-43),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/longest-increasing-subsequence,DP on LIS,Lecture / Reference: https://youtu.be/on2hvxBXJH4
    Largest Divisible Subset|(DP-44),16 · Dynamic Programming,Medium,https://leetcode.com/problems/largest-divisible-subset,DP on LIS,Lecture / Reference: https://youtu.be/gDuZwBW9VvM
    Longest String Chain|(DP-45),16 · Dynamic Programming,Medium,https://leetcode.com/problems/longest-string-chain,DP on LIS,Lecture / Reference: https://youtu.be/YY8iBaYcc4g
    Longest Bitonic Subsequence |(DP-46),16 · Dynamic Programming,Medium,https://takeuforward.org/plus/dsa/problems/longest-bitonic-subsequence,DP on LIS,Lecture / Reference: https://youtu.be/y4vN0WNdrlg
    Number of Longest Increasing Subsequences|(DP-47),16 · Dynamic Programming,Medium,https://leetcode.com/problems/number-of-longest-increasing-subsequence,DP on LIS,Lecture / Reference: https://youtu.be/cKVl1TFdNXg
    Matrix Chain Multiplication|(DP-48),16 · Dynamic Programming,Hard,https://takeuforward.org/plus/dsa/problems/matrix-chain-multiplication,MCM DP | Partition DP,Lecture / Reference: https://youtu.be/vRVfmbCFW7Y
    Matrix Chain Multiplication | Bottom-Up|(DP-49),16 · Dynamic Programming,Hard,https://takeuforward.org/plus/dsa/problems/matrix-chain-multiplication,MCM DP | Partition DP,Lecture / Reference: https://youtu.be/pDCXsbAw5Cg
    Minimum Cost to Cut the Stick|(DP-50),16 · Dynamic Programming,Hard,https://leetcode.com/problems/minimum-cost-to-cut-a-stick,MCM DP | Partition DP,Lecture / Reference: https://youtu.be/xwomavsC86c
    Burst Balloons|(DP-51),16 · Dynamic Programming,Hard,https://leetcode.com/problems/burst-balloons,MCM DP | Partition DP,Lecture / Reference: https://youtu.be/Yz4LlDSlkns
    Evaluate Boolean Expression to True|(DP-52),16 · Dynamic Programming,Hard,https://leetcode.com/problems/parsing-a-boolean-expression,MCM DP | Partition DP,Lecture / Reference: https://youtu.be/MM7fXopgyjw
    Palindrome Partitioning - II|(DP-53),16 · Dynamic Programming,Hard,https://leetcode.com/problems/palindrome-partitioning-ii,MCM DP | Partition DP,Lecture / Reference: https://youtu.be/_H8V5hJUGd0
    Partition Array for Maximum Sum|(DP-54),16 · Dynamic Programming,Medium,https://leetcode.com/problems/partition-array-for-maximum-sum,MCM DP | Partition DP,Lecture / Reference: https://youtu.be/PhWWJmaKfMc
    Maximum Rectangle Area with all 1's|(DP-55),16 · Dynamic Programming,Hard,https://leetcode.com/problems/maximal-rectangle,DP on Squares,Lecture / Reference: https://youtu.be/tOylVCugy9k
    Count Square Submatrices with All Ones|(DP-56),16 · Dynamic Programming,Medium,https://leetcode.com/problems/count-square-submatrices-with-all-ones,DP on Squares,Lecture / Reference: https://youtu.be/auS1fynpnjo
    Implement TRIE | INSERT | SEARCH | STARTSWITH,17 · Tries,Medium,https://leetcode.com/problems/implement-trie-prefix-tree,Theory,Lecture / Reference: https://www.youtube.com/watch?v=dBGUmUQhjaM&list=PLgUwDviBIf0pcIDCZnxhv0LkHf5KzG9zp
    Implement Trie - 2 (Prefix Tree),17 · Tries,Medium,https://takeuforward.org/plus/dsa/problems/trie-implementation-and-advanced-operations,Problems,
    Longest String with All Prefixes,17 · Tries,Hard,https://takeuforward.org/plus/dsa/problems/longest-word-with-all-prefixes,Problems,Lecture / Reference: https://www.youtube.com/watch?v=AWnBa91lThI&list=PLgUwDviBIf0pcIDCZnxhv0LkHf5KzG9zp&index=3
    Number of Distinct Substrings in a String,17 · Tries,Medium,https://takeuforward.org/plus/dsa/problems/number-of-distinct-substrings-in-a-string,Problems,Lecture / Reference: https://www.youtube.com/watch?v=RV0QeTyHZxo&list=PLgUwDviBIf0pcIDCZnxhv0LkHf5KzG9zp&index=4
    Bit PreRequisites for TRIE Problems,17 · Tries,Easy,https://leetcode.com/problems/single-number,Problems,Lecture / Reference: https://youtu.be/5iyuU4hQFrw
    Maximum XOR of two numbers in an array,17 · Tries,Medium,https://leetcode.com/problems/maximum-xor-of-two-numbers-in-an-array,Problems,Lecture / Reference: https://www.youtube.com/watch?v=EIhAwfHubE8&list=PLgUwDviBIf0pcIDCZnxhv0LkHf5KzG9zp&index=6
    Maximum XOR With an Element From Array,17 · Tries,Hard,https://leetcode.com/problems/maximum-xor-with-an-element-from-array,Problems,Lecture / Reference: https://www.youtube.com/watch?v=Q8LhG9Pi5KM&list=PLgUwDviBIf0pcIDCZnxhv0LkHf5KzG9zp&index=7
    Minimum number of bracket reversals needed to make an expression balanced,18 · Strings (Advanced),Medium,https://leetcode.com/problems/minimum-add-to-make-parentheses-valid,Hard Problems,
    Count and say,18 · Strings (Advanced),Medium,https://leetcode.com/problems/count-and-say,Hard Problems,
    Hashing In Strings | Theory,18 · Strings (Advanced),Easy,https://leetcode.com/problems/find-the-index-of-the-first-occurrence-in-a-string,Hard Problems,
    Rabin Karp,18 · Strings (Advanced),Medium,https://leetcode.com/problems/repeated-string-match,Hard Problems,
    Z-Function,18 · Strings (Advanced),Easy,https://leetcode.com/problems/find-the-index-of-the-first-occurrence-in-a-string,Hard Problems,
    KMP algo / LPS(pi) array,18 · Strings (Advanced),Easy,https://leetcode.com/problems/find-the-index-of-the-first-occurrence-in-a-string,Hard Problems,
    Shortest Palindrome,18 · Strings (Advanced),Hard,https://leetcode.com/problems/shortest-palindrome,Hard Problems,
    Longest happy prefix,18 · Strings (Advanced),Hard,https://leetcode.com/problems/longest-happy-prefix,Hard Problems,
    Count palindromic subsequence in given string,18 · Strings (Advanced),Medium,https://takeuforward.org/plus/dsa/problems/count-palindromic-subsequences,Hard Problems,
    C++ STL,01 · Learn the Basics,Medium,https://takeuforward.org/c/c-stl-tutorial-most-frequent-used-stl-containers/,Learn STL/Java-Collections or similar thing in your language,
    Java Collections,01 · Learn the Basics,Easy,https://takeuforward.org/strivers-a2z-dsa-sheet/strivers-a2z-dsa-sheet-course/,Learn STL/Java-Collections or similar thing in your language,
    Patterns,01 · Learn the Basics,Easy,https://takeuforward.org/strivers-a2z-dsa-course/must-do-pattern-problems-before-starting-dsa/,Build-up Logical Thinking,
    """#

    public static let blind75CSV = """
    title,topic,difficulty,url
    Contains Duplicate,Arrays & Hashing,Easy,https://leetcode.com/problems/contains-duplicate/
    Valid Anagram,Arrays & Hashing,Easy,https://leetcode.com/problems/valid-anagram/
    Two Sum,Arrays & Hashing,Easy,https://leetcode.com/problems/two-sum/
    Group Anagrams,Arrays & Hashing,Medium,https://leetcode.com/problems/group-anagrams/
    Top K Frequent Elements,Arrays & Hashing,Medium,https://leetcode.com/problems/top-k-frequent-elements/
    Product of Array Except Self,Arrays & Hashing,Medium,https://leetcode.com/problems/product-of-array-except-self/
    Longest Consecutive Sequence,Arrays & Hashing,Medium,https://leetcode.com/problems/longest-consecutive-sequence/
    Valid Palindrome,Two Pointers,Easy,https://leetcode.com/problems/valid-palindrome/
    3Sum,Two Pointers,Medium,https://leetcode.com/problems/3sum/
    Container With Most Water,Two Pointers,Medium,https://leetcode.com/problems/container-with-most-water/
    Best Time to Buy and Sell Stock,Sliding Window,Easy,https://leetcode.com/problems/best-time-to-buy-and-sell-stock/
    Longest Substring Without Repeating Characters,Sliding Window,Medium,https://leetcode.com/problems/longest-substring-without-repeating-characters/
    Longest Repeating Character Replacement,Sliding Window,Medium,https://leetcode.com/problems/longest-repeating-character-replacement/
    Minimum Window Substring,Sliding Window,Hard,https://leetcode.com/problems/minimum-window-substring/
    Valid Parentheses,Stacks and Queues,Easy,https://leetcode.com/problems/valid-parentheses/
    Find Minimum in Rotated Sorted Array,Binary Search,Medium,https://leetcode.com/problems/find-minimum-in-rotated-array/
    Search in Rotated Sorted Array,Binary Search,Medium,https://leetcode.com/problems/search-in-rotated-sorted-array/
    Reverse Linked List,Linked Lists,Easy,https://leetcode.com/problems/reverse-linked-list/
    Merge Two Sorted Lists,Linked Lists,Easy,https://leetcode.com/problems/merge-two-sorted-lists/
    Reorder List,Linked Lists,Medium,https://leetcode.com/problems/reorder-list/
    Remove Nth Node From End of List,Linked Lists,Medium,https://leetcode.com/problems/remove-nth-node-from-end-of-list/
    Linked List Cycle,Linked Lists,Easy,https://leetcode.com/problems/linked-list-cycle/
    Merge k Sorted Lists,Linked Lists,Hard,https://leetcode.com/problems/merge-k-sorted-lists/
    Invert Binary Tree,Trees,Easy,https://leetcode.com/problems/invert-binary-tree/
    Maximum Depth of Binary Tree,Trees,Easy,https://leetcode.com/problems/maximum-depth-of-binary-tree/
    Same Tree,Trees,Easy,https://leetcode.com/problems/same-tree/
    Subtree of Another Tree,Trees,Easy,https://leetcode.com/problems/subtree-of-another-tree/
    Lowest Common Ancestor of a BST,Binary Search Trees,Medium,https://leetcode.com/problems/lowest-common-ancestor-of-a-binary-search-tree/
    Binary Tree Level Order Traversal,Trees,Medium,https://leetcode.com/problems/binary-tree-level-order-traversal/
    Validate Binary Search Tree,Binary Search Trees,Medium,https://leetcode.com/problems/validate-binary-search-tree/
    Kth Smallest Element in a BST,Binary Search Trees,Medium,https://leetcode.com/problems/kth-smallest-element-in-a-bst/
    Construct Binary Tree from Preorder and Inorder Traversal,Trees,Medium,https://leetcode.com/problems/construct-binary-tree-from-preorder-and-inorder-traversal/
    Binary Tree Maximum Path Sum,Trees,Hard,https://leetcode.com/problems/binary-tree-maximum-path-sum/
    Serialize and Deserialize Binary Tree,Trees,Hard,https://leetcode.com/problems/serialize-and-deserialize-binary-tree/
    Implement Trie (Prefix Tree),Tries,Medium,https://leetcode.com/problems/implement-trie-prefix-tree/
    Design Add and Search Words Data Structure,Tries,Medium,https://leetcode.com/problems/design-add-and-search-words-data-structure/
    Word Search II,Tries,Hard,https://leetcode.com/problems/word-search-ii/
    Find Median from Data Stream,Heaps,Hard,https://leetcode.com/problems/find-median-from-data-stream/
    Combination Sum,Backtracking,Medium,https://leetcode.com/problems/combination-sum/
    Word Search,Backtracking,Medium,https://leetcode.com/problems/word-search/
    Number of Islands,Graphs,Medium,https://leetcode.com/problems/number-of-islands/
    Clone Graph,Graphs,Medium,https://leetcode.com/problems/clone-graph/
    Pacific Atlantic Water Flow,Graphs,Medium,https://leetcode.com/problems/pacific-atlantic-water-flow/
    Course Schedule,Graphs,Medium,https://leetcode.com/problems/course-schedule/
    Climbing Stairs,Dynamic Programming,Easy,https://leetcode.com/problems/climbing-stairs/
    House Robber,Dynamic Programming,Medium,https://leetcode.com/problems/house-robber/
    House Robber II,Dynamic Programming,Medium,https://leetcode.com/problems/house-robber-ii/
    Longest Palindromic Substring,Dynamic Programming,Medium,https://leetcode.com/problems/longest-palindromic-substring/
    Palindromic Substrings,Dynamic Programming,Medium,https://leetcode.com/problems/palindromic-substrings/
    Decode Ways,Dynamic Programming,Medium,https://leetcode.com/problems/decode-ways/
    Coin Change,Dynamic Programming,Medium,https://leetcode.com/problems/coin-change/
    Maximum Product Subarray,Dynamic Programming,Medium,https://leetcode.com/problems/maximum-product-subarray/
    Word Break,Dynamic Programming,Medium,https://leetcode.com/problems/word-break/
    Longest Increasing Subsequence,Dynamic Programming,Medium,https://leetcode.com/problems/longest-increasing-subsequence/
    Unique Paths,Dynamic Programming,Medium,https://leetcode.com/problems/unique-paths/
    Longest Common Subsequence,Dynamic Programming,Medium,https://leetcode.com/problems/longest-common-subsequence/
    Maximum Subarray,Greedy,Medium,https://leetcode.com/problems/maximum-subarray/
    Jump Game,Greedy,Medium,https://leetcode.com/problems/jump-game/
    Insert Interval,Arrays,Medium,https://leetcode.com/problems/insert-interval/
    Merge Intervals,Arrays,Medium,https://leetcode.com/problems/merge-intervals/
    Non-overlapping Intervals,Greedy,Medium,https://leetcode.com/problems/non-overlapping-intervals/
    Rotate Image,Arrays,Medium,https://leetcode.com/problems/rotate-image/
    Spiral Matrix,Arrays,Medium,https://leetcode.com/problems/spiral-matrix/
    Set Matrix Zeroes,Arrays,Medium,https://leetcode.com/problems/set-matrix-zeroes/
    Number of 1 Bits,Bit Manipulation,Easy,https://leetcode.com/problems/number-of-1-bits/
    Counting Bits,Bit Manipulation,Easy,https://leetcode.com/problems/counting-bits/
    Reverse Bits,Bit Manipulation,Easy,https://leetcode.com/problems/reverse-bits/
    Missing Number,Bit Manipulation,Easy,https://leetcode.com/problems/missing-number/
    Sum of Two Integers,Bit Manipulation,Medium,https://leetcode.com/problems/sum-of-two-integers/
    """

    public static var neetCode150CSV: String {
        neetCode150HeadCSV + "\n" + blind75CSV.split(separator: "\n").dropFirst().joined(separator: "\n")
    }

    private static let neetCode150HeadCSV = """
    title,topic,difficulty,url
    Valid Sudoku,Arrays & Hashing,Medium,https://leetcode.com/problems/valid-sudoku/
    Two Sum II,Two Pointers,Medium,https://leetcode.com/problems/two-sum-ii-input-array-is-sorted/
    Trapping Rain Water,Two Pointers,Hard,https://leetcode.com/problems/trapping-rain-water/
    Permutation in String,Sliding Window,Medium,https://leetcode.com/problems/permutation-in-string/
    Sliding Window Maximum,Sliding Window,Hard,https://leetcode.com/problems/sliding-window-maximum/
    Min Stack,Stacks and Queues,Medium,https://leetcode.com/problems/min-stack/
    Evaluate Reverse Polish Notation,Stacks and Queues,Medium,https://leetcode.com/problems/evaluate-reverse-polish-notation/
    Daily Temperatures,Stacks and Queues,Medium,https://leetcode.com/problems/daily-temperatures/
    Car Fleet,Stacks and Queues,Medium,https://leetcode.com/problems/car-fleet/
    Largest Rectangle in Histogram,Stacks and Queues,Hard,https://leetcode.com/problems/largest-rectangle-in-histogram/
    Binary Search,Binary Search,Easy,https://leetcode.com/problems/binary-search/
    Koko Eating Bananas,Binary Search,Medium,https://leetcode.com/problems/koko-eating-bananas/
    Time Based Key-Value Store,Binary Search,Medium,https://leetcode.com/problems/time-based-key-value-store/
    Median of Two Sorted Arrays,Binary Search,Hard,https://leetcode.com/problems/median-of-two-sorted-arrays/
    Copy List with Random Pointer,Linked Lists,Medium,https://leetcode.com/problems/copy-list-with-random-pointer/
    Add Two Numbers,Linked Lists,Medium,https://leetcode.com/problems/add-two-numbers/
    LRU Cache,Linked Lists,Medium,https://leetcode.com/problems/lru-cache/
    Diameter of Binary Tree,Trees,Easy,https://leetcode.com/problems/diameter-of-binary-tree/
    Balanced Binary Tree,Trees,Easy,https://leetcode.com/problems/balanced-binary-tree/
    Count Good Nodes in Binary Tree,Trees,Medium,https://leetcode.com/problems/count-good-nodes-in-binary-tree/
    Task Scheduler,Heaps,Medium,https://leetcode.com/problems/task-scheduler/
    K Closest Points to Origin,Heaps,Medium,https://leetcode.com/problems/k-closest-points-to-origin/
    Subsets II,Backtracking,Medium,https://leetcode.com/problems/subsets-ii/
    Permutations,Backtracking,Medium,https://leetcode.com/problems/permutations/
    Letter Combinations of a Phone Number,Backtracking,Medium,https://leetcode.com/problems/letter-combinations-of-a-phone-number/
    N-Queens,Backtracking,Hard,https://leetcode.com/problems/n-queens/
    Rotting Oranges,Graphs,Medium,https://leetcode.com/problems/rotting-oranges/
    Course Schedule II,Graphs,Medium,https://leetcode.com/problems/course-schedule-ii/
    Redundant Connection,Graphs,Medium,https://leetcode.com/problems/redundant-connection/
    Min Cost to Connect All Points,Graphs,Medium,https://leetcode.com/problems/min-cost-to-connect-all-points/
    Network Delay Time,Graphs,Medium,https://leetcode.com/problems/network-delay-time/
    Partition Equal Subset Sum,Dynamic Programming,Medium,https://leetcode.com/problems/partition-equal-subset-sum/
    Target Sum,Dynamic Programming,Medium,https://leetcode.com/problems/target-sum/
    Edit Distance,Dynamic Programming,Medium,https://leetcode.com/problems/edit-distance/
    Gas Station,Greedy,Medium,https://leetcode.com/problems/gas-station/
    Hand of Straights,Greedy,Medium,https://leetcode.com/problems/hand-of-straights/
    Merge Triplets to Form Target Triplet,Greedy,Medium,https://leetcode.com/problems/merge-triplets-to-form-target-triplet/
    """
}
