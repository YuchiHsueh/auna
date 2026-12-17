# Needed for the exclusion constraint that stops two locked allocations from overlapping on a unit.
class EnableBtreeGist < ActiveRecord::Migration[8.1]
  def change
    enable_extension "btree_gist"
  end
end
