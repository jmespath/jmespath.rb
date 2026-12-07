# frozen_string_literal: true
module JMESPath
  # @api private
  module Util
    # Classes of simple JSON values, which are compared with `==`.
    # Before Ruby 2.4 an integer is a Fixnum or a Bignum, not an Integer.
    SCALARS = {
      String => true, 1.class => true, (2**64).class => true, Float => true,
      NilClass => true, TrueClass => true, FalseClass => true
    }.compare_by_identity.freeze

    class << self
      # Determines if a value is false as defined by JMESPath:
      #
      #   https://github.com/jmespath/jmespath.site/blob/master/docs/proposals/improved-filters.rst#and-expressions-1
      #
      def falsey?(value)
        !value ||
          (value.respond_to?(:to_ary) && value.to_ary.empty?) ||
          (value.respond_to?(:to_hash) && value.to_hash.empty?) ||
          (value.respond_to?(:to_str) && value.to_str.empty?) ||
          (value.respond_to?(:entries) && !value.entries.any?)
        # final case necessary to support Enumerable and Struct
      end

      def as_json(value)
        if value.respond_to?(:to_ary)
          value.to_ary.map { |e| as_json(e) }
        elsif value.respond_to?(:to_hash)
          hash = {}
          value.to_hash.each_pair { |k, v| hash[k] = as_json(v) }
          hash
        elsif value.respond_to?(:to_str)
          value.to_str
        else
          value
        end
      end

      # Returns true if two values are equal as JSON values.
      def json_equal?(left, right)
        # most comparisons are between two simple values
        return left == right if SCALARS[left.class] && SCALARS[right.class]

        Comparison.new.equal_values?(left, right)
      end
    end

    # Compares two values as JSON values without copying them.
    #
    # An expression can build a value that references the same array many
    # times, for example with `[@, @]`, and comparing the array again for
    # every reference can take exponential time. To avoid that, a pair of
    # arrays or hashes that took some work to compare is remembered, and is
    # not compared again.
    #
    # @api private
    class Comparison
      # A pair is remembered if comparing it looked at more values than this.
      # Smaller pairs are cheaper to compare again than to remember.
      REMEMBER_OVER = 64

      def initialize
        @work = 0
        @equal_pairs = nil
      end

      def equal_values?(left, right)
        return left == right if SCALARS[left.class] && SCALARS[right.class]

        left_json = json_type(left)
        right_json = json_type(right)
        if left_json.is_a?(Array) && right_json.is_a?(Array)
          return true if known_equal?(left, right)

          work = @work
          equal = arrays_equal?(left_json, right_json)
        elsif left_json.is_a?(Hash) && right_json.is_a?(Hash)
          return true if known_equal?(left, right)

          work = @work
          equal = hashes_equal?(left_json, right_json)
        else
          return left_json == right_json
        end
        remember(left, right) if equal && @work - work > REMEMBER_OVER
        equal
      end

      private

      def known_equal?(left, right)
        return true if left.equal?(right)

        others = @equal_pairs && @equal_pairs[left]
        others ? others.key?(right) : false
      end

      def remember(left, right)
        @equal_pairs ||= {}.compare_by_identity
        (@equal_pairs[left] ||= {}.compare_by_identity)[right] = true
      end

      # These use `while` instead of a block, because a block adds to the
      # stack and deeply nested values would overflow it sooner.
      def arrays_equal?(left, right)
        size = left.size
        return false unless size == right.size

        @work += size
        i = 0
        while i < size
          # like `==` on an Array, the same object is equal to itself
          return false unless left[i].equal?(right[i]) || equal_values?(left[i], right[i])

          i += 1
        end
        true
      end

      def hashes_equal?(left, right)
        return false unless left.size == right.size

        keys = left.keys
        @work += keys.size
        i = 0
        while i < keys.size
          key = keys[i]
          return false unless right.key?(key)
          return false unless left[key].equal?(right[key]) || equal_values?(left[key], right[key])

          i += 1
        end
        true
      end

      # Converts an array-like, hash-like or string-like object to an Array,
      # Hash or String. Nested values are not converted.
      def json_type(value)
        type = value.class
        if SCALARS[type] || type == Array
          # the common cases, which need no conversion
          value
        elsif type == Hash
          value.compare_by_identity? ? plain_hash(value) : value
        elsif value.respond_to?(:to_ary)
          plain_array(value.to_ary)
        elsif value.respond_to?(:to_hash)
          plain_hash(value.to_hash)
        elsif value.respond_to?(:to_str)
          value.to_str
        else
          value
        end
      end

      # An Array subclass can change how elements are read, and `to_ary` can
      # return something that is not an Array. Copying the elements into a
      # plain Array reads them the way `map` does.
      def plain_array(array)
        array.instance_of?(Array) ? array : array.map { |element| element }
      end

      # A Hash subclass can change how keys are looked up, for example to
      # ignore case, and so can `compare_by_identity`. Copying the entries
      # into a plain Hash compares them by the keys they are stored under.
      def plain_hash(hash)
        return hash if hash.instance_of?(Hash) && !hash.compare_by_identity?

        plain = {}
        hash.each_pair { |key, value| plain[key] = value }
        plain
      end
    end
  end
end
