# frozen_string_literal: true
module JMESPath
  # @api private
  module Nodes
    class Literal < Node
      attr_reader :value

      # The value is frozen, including nested values. A parsed expression
      # can be cached and evaluated many times, and {#visit} returns the same
      # object each time, so it must not be possible to change it.
      def initialize(value)
        @value = deep_freeze(value)
      end

      def visit(_value)
        @value
      end

      private

      def deep_freeze(value)
        case value
        when Hash
          value.each_value { |v| deep_freeze(v) }
        when Array
          value.each { |v| deep_freeze(v) }
        end
        value.freeze
      end
    end
  end
end
